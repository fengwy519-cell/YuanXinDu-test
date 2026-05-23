function frame_set = simulate_frame_set(z_mm, iz_index, test_cfg, cfg, feature_spec)
% simulate_frame_set  对单个 z 离焦量, 仿真并拟合 N_max 帧, 返回原始结果集.
%
%   frame_set = simulate_frame_set(z_mm, iz_index, test_cfg, cfg)              % v0.1.1 行为 (A2)
%   frame_set = simulate_frame_set(z_mm, iz_index, test_cfg, cfg, feature_spec) % v0.1.1+ 通用
%
% 输入:
%   z_mm           double, 当前离焦量 (mm)
%   iz_index       int, 当前 z 在 z_list_mm 中的索引 (1-based), 用于种子构造
%   test_cfg       struct, 来自 config_test. v0.1.1+ 新增字段:
%                    .window_pix_for_this_pattern    覆盖 window_size_pix (可选)
%                    .pattern_name                    供 seed 区分 (可选)
%   cfg            struct, 来自 cfg_default
%   feature_spec   struct (可选), 来自 build_feature_spec; 缺省 = A2 (兼容)
%
% 输出 frame_set struct: (字段同 v0.1.1, 新增 .feature_name, .window_pix)
%   .feature_name        char, e.g. 'A2', 'B3'
%   .window_pix          实际使用的窗口大小
%   .z_mm, .u_true_pix, .v_true_pix, .N_max
%   .u_c_fitted_pix, .v_c_fitted_pix, .sigma_u_pix, .sigma_v_pix
%   .qc_pass_arr, .qc_reason_arr, .n_rings_arr, .rms_fit_pix_arr
%   .psf_sigma_pix, .tier2_used_arr

    if nargin < 5 || isempty(feature_spec)
        feature_spec = build_feature_spec('A2', cfg);
    end

    % --- 窗口大小: 优先用 test_cfg.window_pix_for_this_pattern (上层注入), ---
    % --- 否则用 test_cfg.window_size_pix (v0.1.1 兼容), 否则自适应          ---
    if isfield(test_cfg, 'window_pix_for_this_pattern') ...
            && ~isempty(test_cfg.window_pix_for_this_pattern)
        W = test_cfg.window_pix_for_this_pattern;
    elseif isfield(test_cfg, 'window_size_pix') && ~isempty(test_cfg.window_size_pix)
        W = test_cfg.window_size_pix;
    else
        W = compute_feature_window_pix(feature_spec, cfg);
    end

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
    psf_sigma_pix_recorded = NaN;

    use_z_for_fit = test_cfg.enable_tier2;

    % feature_id 用于种子区分 (避免多 pattern 跑同一 seed_base 时重复)
    feature_id = feature_name_to_id(feature_spec);

    for frame_id = 1:N_max
        seed = uint32(test_cfg.seed_base ...
                    + uint32(iz_index) * 100000 ...
                    + uint32(frame_id) ...
                    + uint32(feature_id) * 1e7);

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

        patch = simulate_feature_patch(feature_spec, params, cfg);

        if frame_id == 1
            psf_sigma_pix_recorded = patch.psf_sigma_used_pix;
        end

        u_init = W / 2;
        v_init = W / 2;

        if use_z_for_fit
            result = fit_feature_center(patch.I_DN, u_init, v_init, ...
                                        feature_spec, cfg, z_mm);
        else
            result = fit_feature_center(patch.I_DN, u_init, v_init, ...
                                        feature_spec, cfg);
        end

        u_c_arr(frame_id)     = result.u_c_pix;
        v_c_arr(frame_id)     = result.v_c_pix;
        sigma_u_arr(frame_id) = result.sigma_center_u_pix;
        sigma_v_arr(frame_id) = result.sigma_center_v_pix;
        qc_pass_arr(frame_id) = logical(result.qc_pass);
        qc_reason_arr{frame_id} = result.qc_reason;
        n_rings_arr(frame_id) = result.n_rings_detected;
        rms_fit_arr(frame_id) = result.rms_fit_pix;

        tier2_used_arr(frame_id) = ...
            ischar(result.qc_reason) && ...
            (strcmp(result.qc_reason, 'ok_degraded_R7_only') || ...
             strcmp(result.qc_reason, 'ok_degraded_unresolved_pair'));
    end

    frame_set = struct();
    frame_set.feature_name     = '';
    if isfield(feature_spec, 'name'), frame_set.feature_name = feature_spec.name; end
    frame_set.window_pix       = W;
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


function fid = feature_name_to_id(spec)
    if ~isfield(spec, 'name') || isempty(spec.name)
        fid = 0;
        return;
    end
    map = struct('A1',1,'A2',2,'A3',3,'A4',4,'B1',5,'B2',6,'B3',7,'B4',8,'B5',9);
    if isfield(map, spec.name)
        fid = map.(spec.name);
    else
        fid = 0;
    end
end
