function lut = lookup_template_uncertainty_lut(pattern_name, z_mm, cfg)
% lookup_template_uncertainty_lut  (Task 4B) 查 template 不确定度 LUT
%
% 用法:
%   lut = lookup_template_uncertainty_lut('A2', 0.5, cfg);
%
% 输入:
%   pattern_name   char, 'A1'..'A4' | 'B1'..'B5'
%   z_mm           标量, 当前 z (mm)
%   cfg            项目 cfg
%
% 输出:
%   lut   struct:
%     .pattern                     pattern_name (透传)
%     .z_mm                        z_mm (透传)
%     .kappa_u, .kappa_v           inflation factor (默认 1.0)
%     .sigma_mc_floor_u_pix        Monte Carlo σ 下限 (pix)
%     .sigma_mc_floor_v_pix
%     .sigma_model_u_pix           模型失配 bias 上限 (pix)
%     .sigma_model_v_pix
%     .nominal_acceptance_class    'unknown' | 'Pass' | 'LowWeight' | 'Reject'
%                                   Task 4B 阶段返回 'unknown', Task 6 后填实际类
%     .source                      'cfg_default' (Task 4B / mode='stub') |
%                                  'cfg_default_fallback' (mode='lut' 但 LUT
%                                  未建立, Task 5 前) |
%                                  'lut_file' (Task 5+, mode='lut' 实际读取)
%
% 设计:
%   Task 4B 阶段 LUT 没建立, 不论 cfg.template_uncertainty_mode 是 'stub' 还是
%   'lut' 都返回 cfg 默认值 (mode='lut' 时 warn 一次). Task 5 nominal MC 后会
%   生成 template_uncertainty_lut.mat, 那时 mode='lut' 路径才会从文件读取.
%
% 用途:
%   被 compute_sigma_used 调用, 提供 max(...) 公式中的 kappa / sigma_mc_floor /
%   sigma_model 三个分量. sigma_fit 由 template_center_covariance 给出,
%   sigma_floor 由 cfg.sigma_floor_pix (WLS 共享) 给出.

if nargin < 3 || isempty(cfg)
    error('lookup_template_uncertainty_lut:no_cfg', ...
        'cfg required for default values');
end

mode = 'stub';
if isfield(cfg, 'template_uncertainty_mode')
    mode = char(cfg.template_uncertainty_mode);
end

switch lower(mode)
    case 'stub'
        lut = build_default_lut(pattern_name, z_mm, cfg);

    case 'lut'
        % Task 5 才实现. Task 4B 阶段 warn 一次然后退回默认.
        persistent warned_once
        if isempty(warned_once)
            warning('lookup_template_uncertainty_lut:lut_not_built', ...
                ['cfg.template_uncertainty_mode=lut requested but LUT file ', ...
                 'not built (Task 5). Falling back to cfg defaults.']);
            warned_once = true;
        end
        lut = build_default_lut(pattern_name, z_mm, cfg);
        lut.source = 'cfg_default_fallback';

    otherwise
        error('lookup_template_uncertainty_lut:bad_mode', ...
            'cfg.template_uncertainty_mode=%s not in {stub,lut}', mode);
end

end


function lut = build_default_lut(pattern_name, z_mm, cfg)
% Read defaults from cfg with isfield 兜底 (老 cfg 不含 Task 4B 字段时给硬编码).
kappa = get_or(cfg, 'template_default_kappa', 1.0);
mc    = get_or(cfg, 'template_default_sigma_mc_floor_pix', 0.01);
model = get_or(cfg, 'template_default_sigma_model_pix', 0.05);

lut = struct( ...
    'pattern',                  char(pattern_name), ...
    'z_mm',                     z_mm, ...
    'kappa_u',                  kappa, ...
    'kappa_v',                  kappa, ...
    'sigma_mc_floor_u_pix',     mc, ...
    'sigma_mc_floor_v_pix',     mc, ...
    'sigma_model_u_pix',        model, ...
    'sigma_model_v_pix',        model, ...
    'nominal_acceptance_class', 'unknown', ...
    'source',                   'cfg_default');
end


function v = get_or(s, fname, default_val)
if isfield(s, fname)
    v = s.(fname);
else
    v = default_val;
end
end
