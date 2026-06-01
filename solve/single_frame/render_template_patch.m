function [template, info] = render_template_patch(feature_spec, N_pix, ...
                                                  u_c_pix, v_c_pix, ...
                                                  sigma_psf_pix, cfg, opts)
% render_template_patch  (Task 2) 模板渲染入口: mask + PSF → 模板
%
% 用法:
%   [T, info] = render_template_patch(spec, 512, 256.3, 256.5, 6.8, cfg);
%
% 输入:
%   feature_spec    struct, build_feature_spec 输出 ('concentric' / 'crosshair')
%   N_pix           标量, 模板尺寸 (pix)
%   u_c_pix         模板中心 u (子像素, 1-based)
%   v_c_pix         模板中心 v
%   sigma_psf_pix   PSF σ (pix); 0 → delta function (无模糊)
%   cfg             struct
%   opts            (可选) struct:
%                     .aa_factor       (传给 render_ideal_pattern_mask, 默认 4)
%                     .psf_radius_factor (传给 build_psf_kernel_gaussian, 默认 3)
%                     .normalize       (传给 apply_psf_to_template, 默认 'peak')
%
% 输出:
%   template        [N_pix × N_pix] double ∈ [0, 1], 1=暗特征核心
%   info            struct:
%                     .feature_name     pattern 名 (从 spec)
%                     .N_pix
%                     .u_c_pix, .v_c_pix
%                     .sigma_psf_pix
%                     .aa_factor
%                     .psf_kernel_size  PSF 核尺寸 K (奇数)
%                     .mask_min/max     mask 数值范围 (检查 anti-alias 正常)
%                     .template_min/max 输出范围
%
% 设计:
%   Task 2 的"基础设施"入口, 后续 fit_template_center (Task 3) 内会调用.
%   - 与仿真器路径独立: 4× aa + 直接 conv2, 不走 oversample+downsample.
%   - 输出供 NCC 初始匹配 (ncc_initial_center) 和未来精拟合 (Task 3).

if nargin < 7 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'aa_factor'),         opts.aa_factor         = 4;      end
if ~isfield(opts, 'psf_radius_factor'), opts.psf_radius_factor = 3;      end
if ~isfield(opts, 'normalize'),         opts.normalize         = 'peak'; end

assert(isstruct(feature_spec) && isfield(feature_spec, 'type'), ...
    'render_template_patch: feature_spec must have .type');
assert(isscalar(sigma_psf_pix) && sigma_psf_pix >= 0, ...
    'render_template_patch: sigma_psf_pix must be non-negative scalar');

% --- (1) 理想 mask ---
mask_opts = struct('aa_factor', opts.aa_factor);
mask = render_ideal_pattern_mask(feature_spec, N_pix, u_c_pix, v_c_pix, ...
                                  cfg, mask_opts);

% --- (2) PSF 核 ---
psf_opts = struct('radius_factor', opts.psf_radius_factor);
psf_kernel = build_psf_kernel_gaussian(sigma_psf_pix, psf_opts);

% --- (3) 卷积 + 归一化 ---
apply_opts = struct('normalize', opts.normalize);
template = apply_psf_to_template(mask, psf_kernel, apply_opts);

% --- info ---
info = struct( ...
    'feature_name',       safe_name(feature_spec), ...
    'N_pix',              N_pix, ...
    'u_c_pix',            u_c_pix, ...
    'v_c_pix',            v_c_pix, ...
    'sigma_psf_pix',      sigma_psf_pix, ...
    'aa_factor',          opts.aa_factor, ...
    'psf_kernel_size',    size(psf_kernel, 1), ...
    'mask_min',           min(mask(:)), ...
    'mask_max',           max(mask(:)), ...
    'template_min',       min(template(:)), ...
    'template_max',       max(template(:)));

end


function nm = safe_name(spec)
if isfield(spec, 'name') && (ischar(spec.name) || isstring(spec.name))
    nm = char(spec.name);
else
    nm = '';
end
end
