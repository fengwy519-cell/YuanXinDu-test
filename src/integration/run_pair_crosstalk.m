function res = run_pair_crosstalk(target_name, neighbor_name, z_mm_list, cfg, opts)
% run_pair_crosstalk - 对一对 (target, neighbor) 图案扫 z, 评估串扰
%
% 流程 (对每个 z):
%   (a) 仿真 isolated target (单图案): 拟合 → baseline (u_iso, v_iso)
%   (b) 仿真 paired: target + neighbor 偏置 grid_pitch_um, 中心间距 = 1 mm:
%        - 把 target 放在画布中心
%        - neighbor 偏置方向: target→neighbor 沿 +u (默认), 1 mm
%   (c) 拟合 target → (u_pair, v_pair)
%   (d) bias = max(|u_pair - u_iso|, |v_pair - v_iso|)
%   (e) 若 bias > threshold → 标记该 z 为串扰
%
% 输入:
%   target_name     char, 'A1..A4' | 'B1..B5'
%   neighbor_name   char
%   z_mm_list       [1 x Nz] double, z 扫描点 (mm)
%   cfg             struct
%   opts            struct (可选):
%     .window_size_pix   (默认 1024, 必须能容纳 target 中心 + neighbor 1 mm 偏置)
%     .seed              uint32 (默认 cfg.run_seed)
%     .neighbor_dir_um   [du_um, dv_um] 偏置方向, 默认 [grid_pitch_um, 0]
%     .bg_DN, .sigma_noise_DN, .bg_tilt_*  仿真背景参数
%     .verbose           logical, 默认 false
%
% 输出 res struct:
%   .target_name, .neighbor_name
%   .z_mm_list             [1 x Nz]
%   .u_iso, .v_iso         [1 x Nz] isolated 拟合中心
%   .u_pair, .v_pair       [1 x Nz] paired 拟合中心
%   .bias_pix              [1 x Nz] = max(|du|, |dv|)
%   .du_pix, .dv_pix       [1 x Nz]
%   .qc_pass_iso, .qc_pass_pair  [1 x Nz] logical
%   .qc_reason_iso, .qc_reason_pair  {1 x Nz} cell
%   .threshold_pix         double = factor × qc_sigma_center_max_pix
%   .z_crosstalk_mm        double, 第一个 bias > threshold 的 |z|; NaN 若全部低于
%   .neighbor_du_um, .neighbor_dv_um
%   .window_size_pix
%   .info                  struct, 含 psf σ 等审计

    if nargin < 5, opts = struct(); end
    if ~isfield(opts, 'window_size_pix'), opts.window_size_pix = []; end   % 自动
    if ~isfield(opts, 'seed'),            opts.seed = cfg.run_seed;    end
    if ~isfield(opts, 'neighbor_dir_um'), opts.neighbor_dir_um = [cfg.grid_pitch_um, 0]; end
    if ~isfield(opts, 'bg_DN'),           opts.bg_DN = cfg.sim_default_bg_DN; end
    if ~isfield(opts, 'sigma_noise_DN'),  opts.sigma_noise_DN = cfg.sim_default_sigma_noise_DN; end
    if ~isfield(opts, 'bg_tilt_u_DN_per_pix'), opts.bg_tilt_u_DN_per_pix = 0; end
    if ~isfield(opts, 'bg_tilt_v_DN_per_pix'), opts.bg_tilt_v_DN_per_pix = 0; end
    if ~isfield(opts, 'verbose'),         opts.verbose = false; end

    Nz = numel(z_mm_list);

    % target / neighbor specs
    target_spec   = build_feature_spec(target_name,   cfg);
    neighbor_spec = build_feature_spec(neighbor_name, cfg);

    % 自动估算所需 window 尺寸:
    % target 放在 patch 中心. neighbor 在 (target + neighbor_dir_um).
    % 必须保证 target 的最远延伸 + neighbor 的最远延伸 + bg margin 都在 patch 内.
    target_max_r_pix   = feature_extent_pix(target_spec,   cfg);
    neighbor_max_r_pix = feature_extent_pix(neighbor_spec, cfg);
    pitch_pix          = norm(opts.neighbor_dir_um) * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    margin_pix         = cfg.feature_mask_margin_pix + 2 * cfg.qc_boundary_margin_pix;

    % patch 半宽 ≥ max(target_max_r, pitch + neighbor_max_r) + margin
    half_width_req = max(target_max_r_pix, pitch_pix + neighbor_max_r_pix) + margin_pix;
    auto_N_pix = 2 * ceil(half_width_req) + 32;
    if isempty(opts.window_size_pix) || opts.window_size_pix < auto_N_pix
        if ~isempty(opts.window_size_pix) && opts.verbose
            fprintf('  [run_pair_crosstalk] auto-bumping window %d → %d\n', ...
                    opts.window_size_pix, auto_N_pix);
        end
        N_pix = auto_N_pix;
    else
        N_pix = opts.window_size_pix;
    end

    % paired composite: target 在 (0,0) 偏置, neighbor 偏置 opts.neighbor_dir_um
    neighbor_sub = neighbor_spec;
    neighbor_sub.du_um = opts.neighbor_dir_um(1);
    neighbor_sub.dv_um = opts.neighbor_dir_um(2);

    target_sub = target_spec;
    target_sub.du_um = 0;
    target_sub.dv_um = 0;

    composite_spec = struct( ...
        'type', 'composite', ...
        'subfeatures', {{target_sub, neighbor_sub}}, ...
        'name', sprintf('%s_with_%s', target_name, neighbor_name));

    % 真中心 = patch 中心
    u_true_pix = N_pix / 2 + 0.5;
    v_true_pix = N_pix / 2 + 0.5;

    res = struct();
    res.target_name     = target_name;
    res.neighbor_name   = neighbor_name;
    res.z_mm_list       = z_mm_list(:).';
    res.u_iso           = nan(1, Nz);
    res.v_iso           = nan(1, Nz);
    res.u_pair          = nan(1, Nz);
    res.v_pair          = nan(1, Nz);
    res.bias_pix        = nan(1, Nz);
    res.du_pix          = nan(1, Nz);
    res.dv_pix          = nan(1, Nz);
    res.qc_pass_iso     = false(1, Nz);
    res.qc_pass_pair    = false(1, Nz);
    res.qc_reason_iso   = repmat({''}, 1, Nz);
    res.qc_reason_pair  = repmat({''}, 1, Nz);
    res.threshold_pix   = cfg.crosstalk_bias_threshold_factor * cfg.qc_sigma_center_max_pix;
    res.z_crosstalk_mm  = NaN;
    res.neighbor_du_um  = opts.neighbor_dir_um(1);
    res.neighbor_dv_um  = opts.neighbor_dir_um(2);
    res.window_size_pix = N_pix;
    res.psf_sigma_pix   = nan(1, Nz);

    for k = 1:Nz
        z = z_mm_list(k);

        params = struct( ...
            'u_true_pix',           u_true_pix, ...
            'v_true_pix',           v_true_pix, ...
            'z_defocus_mm',         z, ...
            'bg_DN',                opts.bg_DN, ...
            'bg_tilt_u_DN_per_pix', opts.bg_tilt_u_DN_per_pix, ...
            'bg_tilt_v_DN_per_pix', opts.bg_tilt_v_DN_per_pix, ...
            'sigma_noise_DN',       opts.sigma_noise_DN, ...
            'window_size_pix',      N_pix, ...
            'seed',                 uint32(opts.seed + k * 7919));

        % (a) isolated
        patch_iso = simulate_feature_patch(target_spec, params, cfg);
        res.psf_sigma_pix(k) = patch_iso.psf_sigma_used_pix;

        result_iso = fit_feature_center(patch_iso.I_DN, u_true_pix, v_true_pix, ...
                                        target_spec, cfg, z);
        res.qc_pass_iso(k)    = logical(result_iso.qc_pass);
        res.qc_reason_iso{k}  = result_iso.qc_reason;
        if result_iso.qc_pass
            res.u_iso(k) = result_iso.u_c_pix;
            res.v_iso(k) = result_iso.v_c_pix;
        end

        % (b) paired
        params_pair = params;
        params_pair.seed = uint32(opts.seed + k * 7919 + 1);
        patch_pair = simulate_feature_patch(composite_spec, params_pair, cfg);

        result_pair = fit_feature_center(patch_pair.I_DN, u_true_pix, v_true_pix, ...
                                         target_spec, cfg, z);
        res.qc_pass_pair(k)   = logical(result_pair.qc_pass);
        res.qc_reason_pair{k} = result_pair.qc_reason;
        if result_pair.qc_pass
            res.u_pair(k) = result_pair.u_c_pix;
            res.v_pair(k) = result_pair.v_c_pix;
        end

        % (c) bias
        if res.qc_pass_iso(k) && res.qc_pass_pair(k)
            res.du_pix(k)   = res.u_pair(k) - res.u_iso(k);
            res.dv_pix(k)   = res.v_pair(k) - res.v_iso(k);
            res.bias_pix(k) = max(abs(res.du_pix(k)), abs(res.dv_pix(k)));
        end

        if opts.verbose
            fprintf('  z=%+5.2f mm: iso=%-5s pair=%-5s bias=%.4f pix\n', ...
                z, ternary(res.qc_pass_iso(k),'PASS','FAIL'), ...
                ternary(res.qc_pass_pair(k),'PASS','FAIL'), res.bias_pix(k));
        end
    end

    % z_crosstalk_threshold = 第一个 |z| 使 bias > threshold (按 |z| 升序)
    [~, z_order] = sort(abs(res.z_mm_list));
    for ii = 1:numel(z_order)
        kk = z_order(ii);
        if res.bias_pix(kk) > res.threshold_pix
            res.z_crosstalk_mm = abs(res.z_mm_list(kk));
            break;
        end
    end
end


function s = ternary(cond, a, b)
    if cond, s = a; else, s = b; end
end


function r_pix = feature_extent_pix(spec, cfg)
% 单特征"最远延伸半径" (pix), 用于 patch 自动定尺.
    scale_pix_per_um = abs(cfg.M_dimless) / cfg.p_um_per_pix;
    switch spec.type
        case 'concentric'
            r_um = max(spec.R_um_arr);
        case 'crosshair'
            % 十字最远点 = 臂端中心 (半长沿轴 + 0 厚度) = length/2
            % 双线: 加上两线最外侧厚度
            if spec.gap_um > 0
                r_um = spec.length_um / 2 + (spec.linewidth_um + spec.gap_um) / 2;
            else
                r_um = spec.length_um / 2 + spec.linewidth_um / 2;
            end
        otherwise
            error('feature_extent_pix:bad_type', spec.type);
    end
    r_pix = r_um * scale_pix_per_um;
end
