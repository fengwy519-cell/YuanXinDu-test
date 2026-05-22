function frame_set = simulate_frame_set(z_mm, iz_index, test_cfg, cfg)
% simulate_frame_set  对单个 z 离焦量, 仿真并拟合 N_max 帧, 返回原始结果集.
%
%   frame_set = simulate_frame_set(z_mm, iz_index, test_cfg, cfg)
%
% 输入:
%   z_mm        double,  当前离焦量 (mm)
%   iz_index    int,     当前 z 在 z_list_mm 中的索引 (1-based), 用于种子构造
%   test_cfg    struct,  来自 config_test
%   cfg         struct,  来自 cfg_default (原项目 cfg)
%
% 输出 frame_set struct:
%   .z_mm                标量, 当前 z
%   .u_true_pix          标量, 真中心 u
%   .v_true_pix          标量, 真中心 v
%   .N_max               帧数 = test_cfg.N_max
%   .u_c_fitted_pix      [N_max×1] 各帧拟合中心 u
%   .v_c_fitted_pix      [N_max×1] 各帧拟合中心 v
%   .sigma_u_pix         [N_max×1] 各帧算法自报 σ_center_u
%   .sigma_v_pix         [N_max×1] 各帧算法自报 σ_center_v
%   .qc_pass_arr         [N_max×1] logical
%   .qc_reason_arr       {N_max×1} cell of char
%   .n_rings_arr         [N_max×1] 各帧 n_rings_detected
%   .rms_fit_pix_arr     [N_max×1] 各帧 result.rms_fit_pix
%   .psf_sigma_pix       标量, 该 z 下 PSF σ (审计用, 取自 patch.psf_sigma_used_pix)
%   .tier2_used_arr      [N_max×1] logical, 该帧是否走了 Tier-2 兜底
%
% 设计:
%   - 真中心固定 = 窗口几何中心 + (delta_u, delta_v) (亚像素偏移)
%   - 每帧用独立种子, 保证统计独立性
%   - 是否启用 Tier-2 由 test_cfg.enable_tier2 控制
%   - QC fail 的帧仍保留 (u_c=NaN), 在 compute_statistics 阶段统一过滤

    %% --- 真中心 (仿真坐标, 局部窗口内 1-based) ---
    % 注意: 真中心对所有 z 固定, 不随 z 漂移 → 隐含远心度真值 θ = 0.
    % delta_u/v_pix 只是亚像素位置偏移 (避免整像素掩盖亚像素能力), 与远心度无关.
    W = test_cfg.window_size_pix;
    u_true_pix = W/2 + test_cfg.delta_u_pix;
    v_true_pix = W/2 + test_cfg.delta_v_pix;

    N_max = test_cfg.N_max;

    %% --- 预分配 ---
    u_c_arr      = NaN(N_max, 1);
    v_c_arr      = NaN(N_max, 1);
    sigma_u_arr  = NaN(N_max, 1);
    sigma_v_arr  = NaN(N_max, 1);
    qc_pass_arr  = false(N_max, 1);
    qc_reason_arr = cell(N_max, 1);
    n_rings_arr  = zeros(N_max, 1);
    rms_fit_arr  = NaN(N_max, 1);
    tier2_used_arr = false(N_max, 1);
    psf_sigma_pix_recorded = NaN;   % 在第 1 帧记一次即可 (与 frame_id 无关)

    %% --- 拟合时是否传 z_mm (启用 Tier-2) ---
    use_z_for_fit = test_cfg.enable_tier2;

    %% --- 逐帧仿真+拟合 ---
    % 帧种子设计: seed_base + iz*1e5 + frame_id (跨 z 唯一)
    for frame_id = 1:N_max
        seed = uint32(test_cfg.seed_base + uint32(iz_index)*100000 + uint32(frame_id));

        params = struct( ...
            'u_true_pix',           u_true_pix, ...
            'v_true_pix',           v_true_pix, ...
            'z_defocus_mm',         z_mm, ...
            'bg_DN',                test_cfg.bg_DN, ...
            'bg_tilt_u_DN_per_pix', test_cfg.bg_tilt_u_DN_per_pix, ...
            'bg_tilt_v_DN_per_pix', test_cfg.bg_tilt_v_DN_per_pix, ...
            'sigma_noise_DN',       test_cfg.sigma_noise_DN, ...
            'window_size_pix',      W, ...
            'seed',                 seed);

        patch = simulate_A2_patch(params, cfg);

        if frame_id == 1
            % 记录该 z 下 PSF σ (仿真器实际使用的值, 用于审计)
            psf_sigma_pix_recorded = patch.psf_sigma_used_pix;
        end

        % 中心初值: 用窗口几何中心 (与实测部署一致, 不偷看真值)
        u_init = W / 2;
        v_init = W / 2;

        if use_z_for_fit
            % 启用 Tier-2 兜底: fit_A2_center 第 5 参数传 z_mm
            result = fit_A2_center(patch.I_DN, u_init, v_init, cfg, z_mm);
        else
            result = fit_A2_center(patch.I_DN, u_init, v_init, cfg);
        end

        % 保留所有帧 (即便 qc_fail), 后续统计时再过滤
        u_c_arr(frame_id)     = result.u_c_pix;
        v_c_arr(frame_id)     = result.v_c_pix;
        sigma_u_arr(frame_id) = result.sigma_center_u_pix;
        sigma_v_arr(frame_id) = result.sigma_center_v_pix;
        qc_pass_arr(frame_id) = logical(result.qc_pass);
        qc_reason_arr{frame_id} = result.qc_reason;
        n_rings_arr(frame_id) = result.n_rings_detected;
        rms_fit_arr(frame_id) = result.rms_fit_pix;

        % 是否走 Tier-2 兜底 (依据 qc_reason)
        tier2_used_arr(frame_id) = ...
            ischar(result.qc_reason) && ...
            strcmp(result.qc_reason, 'ok_degraded_R7_only');
    end

    %% --- 打包输出 ---
    frame_set = struct();
    frame_set.z_mm             = z_mm;
    frame_set.u_true_pix       = u_true_pix;
    frame_set.v_true_pix       = v_true_pix;
    frame_set.N_max            = N_max;
    frame_set.u_c_fitted_pix   = u_c_arr;
    frame_set.v_c_fitted_pix   = v_c_arr;
    frame_set.sigma_u_pix      = sigma_u_arr;
    frame_set.sigma_v_pix      = sigma_v_arr;
    frame_set.qc_pass_arr      = qc_pass_arr;
    frame_set.qc_reason_arr    = qc_reason_arr;
    frame_set.n_rings_arr      = n_rings_arr;
    frame_set.rms_fit_pix_arr  = rms_fit_arr;
    frame_set.psf_sigma_pix    = psf_sigma_pix_recorded;
    frame_set.tier2_used_arr   = tier2_used_arr;
end
