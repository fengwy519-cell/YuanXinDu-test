function patch = simulate_feature_patch(feature_spec, params, cfg)
% simulate_feature_patch - 通用单/复合特征仿真入口
%
% 与 simulate_A2_patch 共用 PSF → 下采样 → 噪声 → 量化 流水线; 仅渲染层
% 通过 feature_spec 参数化. simulate_A2_patch 已改为本函数的薄包装,
% A2 输出 bit-exact 兼容.
%
% 输入:
%   feature_spec  struct, 见 render_feature_canvas.m
%   params        struct, 字段同 simulate_A2_patch:
%                   .u_true_pix              主中心 u (子像素, 1-based 局部)
%                   .v_true_pix              主中心 v
%                   .z_defocus_mm            离焦量
%                   .bg_DN                   背景 DN
%                   .bg_tilt_u_DN_per_pix
%                   .bg_tilt_v_DN_per_pix
%                   .sigma_noise_DN
%                   .window_size_pix         (可选)
%                   .seed                    uint32
%   cfg           struct
%
% 输出 patch struct (字段顺序与 simulate_A2_patch 完全一致, 多出一个
% .feature_spec_snapshot 用于审计):
%   .I_DN                     uint16 [N x N]
%   .u_true_pix
%   .v_true_pix
%   .params_snapshot
%   .window_size_pix
%   .window_origin_u_pix
%   .window_origin_v_pix
%   .psf_sigma_used_pix
%   .feature_spec_snapshot

    % Step 0: 参数 / 窗口处理
    if ~isfield(params, 'window_size_pix') || isempty(params.window_size_pix)
        N_pix = cfg.sim_default_window_pix;
    else
        N_pix = params.window_size_pix;
    end
    assert(isscalar(N_pix) && N_pix > 0 && mod(N_pix, 1) == 0, ...
        'simulate_feature_patch: window_size_pix must be positive integer');

    required_fields = {'u_true_pix', 'v_true_pix', 'z_defocus_mm', ...
                       'bg_DN', 'bg_tilt_u_DN_per_pix', 'bg_tilt_v_DN_per_pix', ...
                       'sigma_noise_DN', 'seed'};
    for k = 1:numel(required_fields)
        assert(isfield(params, required_fields{k}), ...
            sprintf('simulate_feature_patch: params.%s missing', required_fields{k}));
    end

    params_snapshot = params;
    params_snapshot.window_size_pix = N_pix;

    % Step 0.5: stress 扰动参数 (Task 6; 默认 off → 下方各注入点 ~=默认 守卫 → bit-exact)
    if isfield(params, 'stress') && ~isempty(params.stress)
        stress = build_stress_params(params.stress);
    else
        stress = build_stress_params();   % 全 off
    end

    % Step 1: 超采样画布解析渲染
    % stress (靶标径向尺度公差): 缩放 feature_spec; 拟合仍用名义几何 → 失配. 默认 0 → 不缩.
    feature_spec_eff = feature_spec;
    if stress.geom_radial_scale_err ~= 0
        feature_spec_eff = local_scale_feature_spec(feature_spec, ...
                                                    1 + stress.geom_radial_scale_err);
    end
    % stress (台 runout): 随 z 线性横向漂移 (odd-in-z → 伪 θ). 特征实际移动到 u_true+runout·z,
    % 但 patch.u_true_pix 仍记**名义** u_true (无 runout 参考), 使下游 θ̂-vs-名义 捕获 runout
    % 伪 θ = σ_model. 默认 runout=0 → du=0 → bit-exact.
    du_runout_pix = stress.runout_u_pix_per_mm * params.z_defocus_mm;
    dv_runout_pix = stress.runout_v_pix_per_mm * params.z_defocus_mm;

    N_canvas   = N_pix * cfg.sim_oversample;
    u_c_canvas = (params.u_true_pix + du_runout_pix - 0.5) * cfg.sim_oversample + 0.5;
    v_c_canvas = (params.v_true_pix + dv_runout_pix - 0.5) * cfg.sim_oversample + 0.5;

    I_canvas = render_feature_canvas(N_canvas, u_c_canvas, v_c_canvas, ...
                                     feature_spec_eff, cfg);

    % Step 2: PSF σ
    [sigma_psf_sub_pix, psf_info] = compute_psf_sigma(params.z_defocus_mm, cfg);

    % stress (额外各向同性模糊): 简易 PSF 失配, sub-pix 尺度 RSS 合成. 默认 0 → 直接沿用, bit-exact.
    sigma_psf_eff = sigma_psf_sub_pix;
    if stress.psf_extra_sigma_pix > 0
        extra_sub_pix = stress.psf_extra_sigma_pix * cfg.sim_oversample;
        sigma_psf_eff = sqrt(sigma_psf_sub_pix^2 + extra_sub_pix^2);
    end

    % Step 3: PSF 卷积
    I_canvas_blurred = apply_PSF(I_canvas, sigma_psf_eff);

    % Step 4: 10×10 box-average 下采样 (与 simulate_A2_patch 完全一致的 reshape)
    S = cfg.sim_oversample;
    I_reshaped    = reshape(I_canvas_blurred, S, N_pix, S, N_pix);
    I_downsampled = squeeze(mean(mean(I_reshaped, 1), 3));

    % Step 5: 背景 + 噪声 + 12-bit 量化
    [I_DN_uint16, ~] = add_background_and_noise(I_downsampled, params, cfg);

    % Step 6: 输出 struct (字段顺序与 simulate_A2_patch 一致)
    patch.I_DN                  = I_DN_uint16;
    patch.u_true_pix            = params.u_true_pix;
    patch.v_true_pix            = params.v_true_pix;
    patch.params_snapshot       = params_snapshot;
    patch.window_size_pix       = N_pix;
    patch.window_origin_u_pix   = 0;
    patch.window_origin_v_pix   = 0;
    patch.psf_sigma_used_pix    = psf_info.sigma_psf_pix;
    patch.feature_spec_snapshot = feature_spec;
end


% =========================================================================
function spec = local_scale_feature_spec(spec, k)
% (Task 6 stress) 按比例 k 缩放特征几何 (靶标尺度公差): concentric 缩半径, crosshair 缩长/宽/gap.
switch spec.type
    case 'concentric'
        spec.R_um_arr = spec.R_um_arr * k;
    case 'crosshair'
        spec.length_um    = spec.length_um * k;
        spec.linewidth_um = spec.linewidth_um * k;
        if isfield(spec, 'gap_um'), spec.gap_um = spec.gap_um * k; end
    otherwise
        error('local_scale_feature_spec:bad_type', '不支持的 feature type: %s', spec.type);
end
end
