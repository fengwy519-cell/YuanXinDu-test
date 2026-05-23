function [N_pix, info] = compute_feature_window_pix(feature_spec, cfg, opts)
% compute_feature_window_pix  按 pattern 几何 + PSF + 背景余量, 自适应计算拟合 ROI 大小
%
% 用法:
%   [N_pix, info] = compute_feature_window_pix(feature_spec, cfg)
%   [N_pix, info] = compute_feature_window_pix(feature_spec, cfg, opts)
%
% 设计动机:
%   v0.1.1 单 A2 时所有窗口固定 512 pix; 扩展到 9 patterns 后单一窗口不再适用:
%     - A1 (R7=500μm=200pix) 需要 ≥ 480 pix, 512 勉强
%     - A4 (R7=62.5μm=25pix) 用 512 pix 浪费 (97% 是 bg)
%     - B5 (length=500μm)   需要 ≥ 460 pix
%   本函数给出"刚刚好"的窗口尺寸, 满足:
%     (1) 特征本体完整 (feature_extent)
%     (2) feature_mask 外有足够 bg 拟合区 (bg_margin)
%     (3) PSF 边缘 (3σ) 不超出窗口 (psf_extent)
%   向上圆整到 16 的倍数, 便于内存对齐.
%
% 输入:
%   feature_spec    struct, 来自 build_feature_spec(name, cfg). 必含字段:
%                     .type      'concentric' | 'crosshair'
%                     concentric: .R_um_arr
%                     crosshair : .length_um, .linewidth_um, .gap_um
%   cfg             struct, 来自 cfg_default. 用到 .p_um_per_pix, .M_dimless,
%                     .z_nominal_mm, .feature_mask_margin_pix, .qc_boundary_margin_pix
%   opts            struct (可选), 字段:
%     .z_max_mm           PSF 边缘评估用的 |z| 极值, 默认 max(abs(cfg.z_nominal_mm))
%     .extra_margin_pix   额外余量, 默认 16
%     .min_window_pix     最小窗口下限, 默认 128 (防止小 pattern 给出过小窗口)
%     .max_window_pix     最大窗口上限, 默认 2048 (防 A1 极端配置内存爆炸)
%     .round_to           向上圆整到该数的倍数, 默认 16
%
% 输出:
%   N_pix       int, 推荐窗口大小 (pix), 永远 ≥ 128 且 ≤ 2048, 是 16 的倍数
%   info        struct, 中间量 (供报告/调试):
%     .feature_extent_pix    特征本体几何半延伸 (pix, 不含 PSF)
%     .psf_extent_pix        PSF 半径 (3σ) at z_max (pix)
%     .bg_margin_pix         feature_mask 外的 bg 拟合余量 (pix)
%     .half_width_pix        总半宽 = sum 上述三项
%     .feature_name          pattern 名 (若 spec 含 .name)
%
% 示例 (典型输出, M=-1, p=2.5μm/pix, z_max=1.5mm):
%   A1  → N_pix ≈ 704 pix
%   A2  → N_pix ≈ 432 pix
%   A3  → N_pix ≈ 320 pix
%   A4  → N_pix ≈ 352 pix
%   B1-B5 → N_pix ≈ 512 pix

    %% ========== 1. 解析可选参数, 填默认 ==========
    if nargin < 3, opts = struct(); end
    if ~isfield(opts, 'z_max_mm')
        % PSF σ 随 |z| 单调增, 用最大 |z| 给出最坏情况下的边缘评估
        opts.z_max_mm = max(abs(cfg.z_nominal_mm));
    end
    if ~isfield(opts, 'extra_margin_pix'), opts.extra_margin_pix = 16;  end
    if ~isfield(opts, 'min_window_pix'),   opts.min_window_pix   = 128; end
    if ~isfield(opts, 'max_window_pix'),   opts.max_window_pix   = 2048; end
    if ~isfield(opts, 'round_to'),         opts.round_to         = 16;  end

    %% ========== 2. 物方→像方比例 ==========
    % p_um_per_pix 是 sensor 像素物理大小 (μm/pix); M 是放大率 (dimensionless).
    % 物方 1 μm 在 sensor 上对应 |M|/p (pix/μm). 用 |M| 取放大率绝对值, 与方向无关.
    scale_pix_per_um = abs(cfg.M_dimless) / cfg.p_um_per_pix;

    %% ========== 3. 特征本体几何半延伸 ==========
    % concentric: 最外环半径 R7 就是几何半延伸
    % crosshair : 沿臂长方向 = length/2; 沿厚度方向 = linewidth(+gap/2 if 双线)
    %             取两者较大值, 保证两轴都覆盖
    switch feature_spec.type
        case 'concentric'
            r_um = max(feature_spec.R_um_arr);
        case 'crosshair'
            if feature_spec.gap_um > 0
                % 双线: 中心 → 内缘 (gap/2) → 外缘 (gap/2 + linewidth)
                half_thick = feature_spec.linewidth_um + feature_spec.gap_um / 2;
            else
                % 单线: 中心 → 一侧线宽 / 2
                half_thick = feature_spec.linewidth_um / 2;
            end
            r_um = max(feature_spec.length_um / 2, half_thick);
        otherwise
            error('compute_feature_window_pix:bad_type', ...
                  'unsupported feature type %s', feature_spec.type);
    end
    feature_extent_pix = r_um * scale_pix_per_um;

    %% ========== 4. PSF 边缘评估 (3σ) ==========
    % compute_psf_sigma 算几何+Airy 复合 PSF, 在 |z| 越大处 σ 越大.
    % 取 3σ 作为"PSF 半径"是工程惯例 (>99.7% 能量在 3σ 内).
    [~, psf_info] = compute_psf_sigma(opts.z_max_mm, cfg);
    psf_extent_pix = 3 * psf_info.sigma_psf_pix;

    %% ========== 5. 背景拟合余量 ==========
    % bg 平面拟合需要 feature_mask 之外的"空白"区域支持. margin 含两部分:
    %   feature_mask_margin_pix: feature 外延的安全距 (避免边缘点污染 bg 拟合)
    %   qc_boundary_margin_pix : 边界 QC 警戒带, 防中心初值过靠近窗口边
    bg_margin_pix = cfg.feature_mask_margin_pix + cfg.qc_boundary_margin_pix;

    %% ========== 6. 合成窗口大小 ==========
    half_width_pix = feature_extent_pix + psf_extent_pix + bg_margin_pix;
    % 全宽 = 2*半宽 + 额外余量, 圆整到 round_to 的倍数, 再钳制到 [min, max]
    N_raw = 2 * ceil(half_width_pix) + opts.extra_margin_pix;
    N_pix = opts.round_to * ceil(N_raw / opts.round_to);
    N_pix = max(N_pix, opts.min_window_pix);
    N_pix = min(N_pix, opts.max_window_pix);

    %% ========== 7. 打包诊断信息 ==========
    info.feature_extent_pix = feature_extent_pix;
    info.psf_extent_pix     = psf_extent_pix;
    info.bg_margin_pix      = bg_margin_pix;
    info.half_width_pix     = half_width_pix;
    info.feature_name       = '';
    if isfield(feature_spec, 'name'), info.feature_name = feature_spec.name; end
end
