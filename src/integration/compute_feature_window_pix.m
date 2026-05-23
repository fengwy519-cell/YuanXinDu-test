function [N_pix, info] = compute_feature_window_pix(feature_spec, cfg, opts)
% compute_feature_window_pix - 按 pattern 几何延伸 + PSF 边缘 + bg margin 自适应算 ROI 大小
%
% 用于多 pattern 远心度反算 / 算法精度测试时, 为每个 pattern 选合适的拟合窗口.
% 单一全局窗口对小 pattern (A4) 浪费, 对大 pattern (A1) 不够; 本函数给出
% 确定性的、可重复的"刚刚好"窗口尺寸 (向上圆整到 16 的倍数).
%
% 公式:
%   half_width_pix = feature_extent_pix + bg_margin_pix + psf_extent_pix(z_max)
%   N_pix          = 2 * ceil(half_width_pix) + 32, 向上圆整到 16 的倍数
%
% 输入:
%   feature_spec   struct, 来自 build_feature_spec(name, cfg)
%   cfg            struct, cfg_default
%   opts           struct (可选):
%     .z_max_mm        double, 用于估算 PSF 边缘 (默认 max(abs(cfg.z_nominal_mm)))
%     .extra_margin_pix double, 额外余量 (默认 16)
%     .min_window_pix  double, 最小窗口 (默认 128)
%     .max_window_pix  double, 最大窗口 (默认 2048, 防 A1 失控)
%     .round_to        double, 圆整到 (默认 16)
%
% 输出:
%   N_pix          int, 推荐窗口大小 (pix)
%   info           struct, 各中间量:
%     .feature_extent_pix    pattern 几何半延伸 (pix, 不含 PSF)
%     .psf_extent_pix        PSF 半径 (= 3σ) at z_max (pix)
%     .bg_margin_pix         feature_mask 外 bg 拟合余量 (pix)
%     .half_width_pix        总半宽 = sum 上述
%     .feature_name          pattern 名 (若 spec 含 .name)

    if nargin < 3, opts = struct(); end
    if ~isfield(opts, 'z_max_mm')
        opts.z_max_mm = max(abs(cfg.z_nominal_mm));
    end
    if ~isfield(opts, 'extra_margin_pix'), opts.extra_margin_pix = 16;  end
    if ~isfield(opts, 'min_window_pix'),   opts.min_window_pix   = 128; end
    if ~isfield(opts, 'max_window_pix'),   opts.max_window_pix   = 2048; end
    if ~isfield(opts, 'round_to'),         opts.round_to         = 16;  end

    scale_pix_per_um = abs(cfg.M_dimless) / cfg.p_um_per_pix;

    % feature 几何半延伸
    switch feature_spec.type
        case 'concentric'
            r_um = max(feature_spec.R_um_arr);
        case 'crosshair'
            % 沿臂长方向 = length/2, 沿厚度方向 = (双线)linewidth+gap/2 或 (单线)linewidth/2
            if feature_spec.gap_um > 0
                half_thick = feature_spec.linewidth_um + feature_spec.gap_um / 2;
            else
                half_thick = feature_spec.linewidth_um / 2;
            end
            r_um = max(feature_spec.length_um / 2, half_thick);
        otherwise
            error('compute_feature_window_pix:bad_type', ...
                  'unsupported feature type %s', feature_spec.type);
    end
    feature_extent_pix = r_um * scale_pix_per_um;

    % PSF 边缘 (3σ) at z_max
    [~, psf_info] = compute_psf_sigma(opts.z_max_mm, cfg);
    psf_extent_pix = 3 * psf_info.sigma_psf_pix;

    % bg margin: feature_mask 外要留够 bg 拟合空间
    bg_margin_pix = cfg.feature_mask_margin_pix + cfg.qc_boundary_margin_pix;

    half_width_pix = feature_extent_pix + psf_extent_pix + bg_margin_pix;
    N_raw = 2 * ceil(half_width_pix) + opts.extra_margin_pix;

    % 圆整到 round_to 的倍数
    N_pix = opts.round_to * ceil(N_raw / opts.round_to);

    N_pix = max(N_pix, opts.min_window_pix);
    N_pix = min(N_pix, opts.max_window_pix);

    info.feature_extent_pix = feature_extent_pix;
    info.psf_extent_pix     = psf_extent_pix;
    info.bg_margin_pix      = bg_margin_pix;
    info.half_width_pix     = half_width_pix;
    info.feature_name       = '';
    if isfield(feature_spec, 'name'), info.feature_name = feature_spec.name; end
end
