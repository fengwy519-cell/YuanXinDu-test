function patch = make_synthetic_A2_for_test(params, cfg)
% make_synthetic_A2_for_test  拟合侧测试用 简化版 A2 patch 合成.
%
%   patch = make_synthetic_A2_for_test(params, cfg)
%
% 与仿真侧 simulate_A2_patch 的接口契约对齐 (字段名 / 类型), 但实现是简化版,
% 仅用于 拟合侧单元测试自洽. 真实仿真侧 simulate_A2_patch 上线后, 测试可替换为
% 调用真实接口.
%
% 输入 params (struct):
%   .u_true_pix              真中心 u (亚像素)
%   .v_true_pix              真中心 v
%   .z_defocus_mm            离焦量 mm
%   .bg_DN                   背景平均 DN
%   .bg_tilt_u_DN_per_pix    背景沿 u 方向梯度
%   .bg_tilt_v_DN_per_pix    背景沿 v 方向梯度
%   .sigma_noise_DN          高斯噪声 std
%   .window_size_pix         窗口大小 (奇数或偶数皆可)
%   .seed                    uint32 随机种子
%
% 输出 patch (与契约一致):
%   .I_DN                    uint16 [N x N], 12-bit 灰度 (0-4095)
%   .u_true_pix              double
%   .v_true_pix              double
%   .params_snapshot         struct
%   .window_size_pix         double
%   .window_origin_u_pix     0   (本周局部坐标)
%   .window_origin_v_pix     0
%   .psf_sigma_used_pix      double, 实际 PSF σ (用于调试)
%
% 简化实现 (不替代仿真侧 v0.1):
%   - 高过采 (K=cfg.sim_oversample) 离散化几何
%   - 按 A2 几何 (7 圆) 给暗 / 亮区赋值
%   - 卷积单个 Gaussian (按背景文档第 7 章公式 合成 sigma_PSF)
%   - 平均下采样到目标分辨率
%   - 加背景倾斜 + Gaussian 噪声
%   - 量化到 uint16 0..4095
%
% v0.1.1, 2026-05-19.

    % ---- 随机种子 ----
    rng(double(params.seed));

    % ---- 几何 ----
    N    = params.window_size_pix;
    K    = cfg.sim_oversample;
    p_um = cfg.p_um_per_pix;
    sub_um = p_um / K;

    R_um   = cfg.A2_R_um;
    n_edge = numel(R_um);

    % ---- 暗 / 亮 序列 (由小 r 到大 r):
    %   dark, bright, dark, bright, dark, bright, dark, bright(背景)
    is_bright_zone = [false, true, false, true, false, true, false, true];

    % 暗 DN / 亮 DN 设定 (亮 ≈ bg_DN, 暗 ≈ ~10% bg)
    bright_DN = params.bg_DN;
    dark_DN   = 0.05 * params.bg_DN;

    % ---- 高过采 canvas (尺寸 N*K x N*K) ----
    canvas_pix_size = N * K;

    % 像素中心位置 (sub-pixel 坐标), 注意以 1-based 大像素 1..N 为基, 子像素中心:
    % sub_u(i) = (i - 0.5) / K + 0.5,   i = 1..N*K
    sub_u = ((1:canvas_pix_size) - 0.5) / K + 0.5;
    sub_v = ((1:canvas_pix_size) - 0.5) / K + 0.5;

    [SU, SV] = meshgrid(sub_u, sub_v);

    % 距中心 (大像素单位)
    R_dist_pix = sqrt((SU - params.u_true_pix).^2 + (SV - params.v_true_pix).^2);
    R_dist_um  = R_dist_pix * p_um;

    % 按 R 找所属 zone, zone_idx = 1..8
    %   zone 1: r in [0, R_um(1)),  zone 2: [R_um(1), R_um(2)), ...
    %   zone 8: [R_um(7), Inf)
    canvas_DN = zeros(canvas_pix_size, canvas_pix_size, 'double');
    zone_thresholds = [0, R_um, Inf];
    for z = 1:8
        zone_mask = (R_dist_um >= zone_thresholds(z)) & ...
                    (R_dist_um <  zone_thresholds(z + 1));
        if is_bright_zone(z)
            canvas_DN(zone_mask) = bright_DN;
        else
            canvas_DN(zone_mask) = dark_DN;
        end
    end

    % ---- PSF 合成 (背景文档第 7 章) ----
    R_geo_um   = cfg.NA_obj_dimless * abs(params.z_defocus_mm) * 1000;
    sigma_geo_um = R_geo_um * cfg.psf_geom_disk_to_sigma_factor;

    r_airy_um   = 0.61 * cfg.lambda_um / cfg.NA_img_dimless;
    sigma_airy_um = r_airy_um * cfg.psf_airy_sigma_factor;

    sigma_psf_um     = sqrt(sigma_geo_um^2 + sigma_airy_um^2);
    sigma_psf_sub_pix = sigma_psf_um / sub_um;

    if sigma_psf_sub_pix > 0.1
        canvas_DN = gaussian_blur(canvas_DN, sigma_psf_sub_pix);
    end

    % ---- 平均下采样 K x K → N x N ----
    canvas_reshaped = reshape(canvas_DN, K, N, K, N);
    I_DN_double = squeeze(mean(mean(canvas_reshaped, 1), 3));

    % ---- 背景倾斜 ----
    [U_pix, V_pix] = meshgrid(1:N, 1:N);
    u_mid = (N + 1) / 2;
    v_mid = (N + 1) / 2;
    bg_add = params.bg_tilt_u_DN_per_pix * (U_pix - u_mid) ...
           + params.bg_tilt_v_DN_per_pix * (V_pix - v_mid);

    % 倾斜叠加: 仅在背景区有意义, 但简化为全图加 (与真实仿真行为一致 — tilt
    % 是叠加在背景 plane 上, 暗/亮特征都跟着浮动)
    I_DN_double = I_DN_double + bg_add;

    % ---- 噪声 ----
    if params.sigma_noise_DN > 0
        I_DN_double = I_DN_double + params.sigma_noise_DN * randn(size(I_DN_double));
    end

    % ---- 量化到 uint16 0..4095 ----
    I_DN_double = max(0, min(4095, round(I_DN_double)));
    I_DN = uint16(I_DN_double);

    % ---- 输出 ----
    patch.I_DN                 = I_DN;
    patch.u_true_pix           = params.u_true_pix;
    patch.v_true_pix           = params.v_true_pix;
    patch.params_snapshot      = params;
    patch.window_size_pix      = N;
    patch.window_origin_u_pix  = 0;
    patch.window_origin_v_pix  = 0;
    patch.psf_sigma_used_pix   = sigma_psf_um / p_um;
end


function out = gaussian_blur(in, sigma)
% gaussian_blur  分离式 1D Gaussian 卷积 (不依赖 Image Processing Toolbox).
%   sigma 单位 与 in 像素对齐.

    if sigma <= 0
        out = in;
        return;
    end

    half_w = ceil(3 * sigma);
    x = (-half_w : half_w);
    g = exp(-x.^2 / (2 * sigma^2));
    g = g / sum(g);

    % 水平 + 垂直
    tmp = conv2(in, g(:)', 'same');
    out = conv2(tmp, g(:), 'same');
end
