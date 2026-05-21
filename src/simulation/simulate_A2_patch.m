function patch = simulate_A2_patch(params, cfg)
% simulate_A2_patch - 生成带噪 12-bit 局部 A2 同心圆图像 (v0.1.1)
%
% 严格按 PROJECT_BACKGROUND.md 第 5.1 节接口契约和第 11 章硬性规则.
%
% 处理流程:
%   Step 0: 参数处理 (window_size_pix 优先 params, 否则 cfg 默认值)
%   Step 1: 超采样画布解析渲染 A2 几何      (render_A2_analytical.m)
%   Step 2: 计算 PSF σ                       (compute_psf_sigma.m)
%   Step 3: PSF 高斯卷积                     (apply_PSF.m)
%   Step 4: 10×10 box-average 下采样
%   Step 5: 背景倾斜 + 噪声 + 12-bit 量化    (add_background_and_noise.m)
%   Step 6: 输出 patch struct
%
% 输入 params (struct):
%   .u_true_pix              double, 真中心 u (子像素, 局部 1-based 坐标)
%   .v_true_pix              double, 真中心 v
%   .z_defocus_mm            double, 离焦量, 0 = 在焦
%   .bg_DN                   double, 平均背景 DN (典型 2000-3000)
%   .bg_tilt_u_DN_per_pix    double, 背景沿 u 方向梯度
%   .bg_tilt_v_DN_per_pix    double, 背景沿 v 方向梯度
%   .sigma_noise_DN          double, 等效高斯噪声 std
%   .window_size_pix         double, 输出图大小 (可选, 默认 cfg.sim_default_window_pix)
%   .seed                    uint32, 随机种子
%
% 输出 patch (struct):
%   .I_DN                     uint16 [N x N], 12-bit 仿真图 (0-4095)
%   .u_true_pix               double, 真中心 (回传)
%   .v_true_pix               double
%   .params_snapshot          struct, 输入参数副本 (审计用)
%   .window_size_pix          double
%   .window_origin_u_pix      double, 窗口左上角全局 u (v0.1 单 patch = 0)
%   .window_origin_v_pix      double
%   .psf_sigma_used_pix       double, 实际使用的 PSF σ (pix), 调试/审计用

    %% =====================================================================
    %% Step 0: 参数处理
    %% =====================================================================
    % window_size_pix 优先 params, 否则 cfg 默认值
    if ~isfield(params, 'window_size_pix') || isempty(params.window_size_pix)
        N_pix = cfg.sim_default_window_pix;
    else
        N_pix = params.window_size_pix;
    end
    assert(isscalar(N_pix) && N_pix > 0 && mod(N_pix, 1) == 0, ...
        'simulate_A2_patch: window_size_pix must be positive integer');

    % 其他必需字段检查 (按接口契约)
    required_fields = {'u_true_pix', 'v_true_pix', 'z_defocus_mm', ...
                       'bg_DN', 'bg_tilt_u_DN_per_pix', 'bg_tilt_v_DN_per_pix', ...
                       'sigma_noise_DN', 'seed'};
    for k = 1:numel(required_fields)
        assert(isfield(params, required_fields{k}), ...
            sprintf('simulate_A2_patch: params.%s missing', required_fields{k}));
    end

    % 把缺省的 window_size_pix 写回 params 副本, 方便快照
    params_snapshot = params;
    params_snapshot.window_size_pix = N_pix;

    %% =====================================================================
    %% Step 1: 超采样画布解析渲染
    %% =====================================================================
    % 画布总尺寸: 每个图像像素拆成 S = sim_oversample 个 sub-pix
    N_canvas = N_pix * cfg.sim_oversample;

    % 1-based 图像像素中心 → 1-based 画布像素中心
    % 图像 pixel k 的中心覆盖画布 pix [(k-1)*S+1, k*S], 几何中心在 k*S - (S-1)/2
    % 即 (k-0.5)*S + 0.5, 这里 S = sim_oversample
    % 该映射保证: 子像素位移 (u_true 非整数) 完全在解析渲染阶段精确表达,
    % 不依赖任何后续插值, 避免锯齿伪迹.
    u_c_canvas = (params.u_true_pix - 0.5) * cfg.sim_oversample + 0.5;
    v_c_canvas = (params.v_true_pix - 0.5) * cfg.sim_oversample + 0.5;

    % 在画布上按 A2 7 段半径硬比较生成 0/1 二值图 (亮 = 1, 暗 = 0)
    I_canvas = render_A2_analytical(N_canvas, u_c_canvas, v_c_canvas, cfg);

    %% =====================================================================
    %% Step 2: PSF σ 计算
    %% =====================================================================
    [sigma_psf_sub_pix, psf_info] = compute_psf_sigma(params.z_defocus_mm, cfg);

    %% =====================================================================
    %% Step 3: PSF 卷积
    %% =====================================================================
    I_canvas_blurred = apply_PSF(I_canvas, sigma_psf_sub_pix);

    %% =====================================================================
    %% Step 4: 10×10 box-average 下采样
    %% =====================================================================
    % 物理意义: 模拟相机像素积分采样, 把 S×S sub-pix 块求均值得到 1 个输出像素.
    % 矢量化实现, 避免 imresize 实现细节依赖.
    % reshape(A, S, N, S, N) 然后对 dim 1 和 dim 3 求均值.
    % 注意 MATLAB column-major: dim 1 = 第一维快变, 对应 super-pixel 内沿行.
    S = cfg.sim_oversample;
    I_reshaped = reshape(I_canvas_blurred, S, N_pix, S, N_pix);
    I_downsampled = squeeze(mean(mean(I_reshaped, 1), 3));   % [N_pix x N_pix]

    %% =====================================================================
    %% Step 5: 背景 + 噪声 + 12-bit 量化
    %% =====================================================================
    [I_DN_uint16, ~] = add_background_and_noise(I_downsampled, params, cfg);

    %% =====================================================================
    %% Step 6: 输出 struct
    %% =====================================================================
    patch.I_DN                = I_DN_uint16;
    patch.u_true_pix          = params.u_true_pix;
    patch.v_true_pix          = params.v_true_pix;
    patch.params_snapshot     = params_snapshot;
    patch.window_size_pix     = N_pix;
    patch.window_origin_u_pix = 0;       % v0.1 单 patch, 无全局坐标
    patch.window_origin_v_pix = 0;
    patch.psf_sigma_used_pix  = psf_info.sigma_psf_pix;
end
