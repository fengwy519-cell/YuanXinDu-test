function cfg = validate_pipeline_config(cfg)
% validate_pipeline_config  Task 0 Pipeline 模式开关二次校验
%
% 用法:
%   cfg = validate_pipeline_config(cfg);
%
% 目的:
%   在 validate_cfg 基础上对 Pipeline 模式开关 (Task 0 新增) 做集中检查,
%   供入口脚本 (run_pattern_telecentricity / run_end_to_end_demo) 在调用
%   validate_cfg 之后再调一次, 形成"防御性二次校验". 调用本函数前默认
%   cfg 已经过 validate_cfg, 但本函数对所有自身相关字段也做完整校验,
%   不假设上游一定执行过.
%
% 校验项:
%   1. estimator_mode             ∈ {'legacy','template_shadow','template_primary'}
%   2. template_uncertainty_mode  ∈ {'stub','lut'}
%   3. report_mode                ∈ {'simulation','measurement'}
%   4. template_primary_patterns  cell of {'A1'..'A4','B1'..'B5'}
%   5. use_pattern_z_acceptance   logical scalar
%   6. 交叉约束: template_primary 模式下 template_primary_patterns 不能为空
%   7. 交叉约束: use_pattern_z_acceptance=true 时 estimator_mode 不能为 legacy
%      (acceptance 表只在模板路径下有意义)
%   8. (Task 4B) template_default_kappa             scalar > 0 finite
%   9. (Task 4B) template_default_sigma_mc_floor_pix scalar >= 0 finite
%  10. (Task 4B) template_default_sigma_model_pix    scalar >= 0 finite
%  11. (Task 5C) template_uncertainty_lut_path       非空 char (字符路径)
%
% 输入/输出:
%   cfg in/out 透传, 不修改任何字段. 非法配置直接 error, 不静默 fallback.

if ~isstruct(cfg)
    error('validate_pipeline_config:invalid', 'cfg must be a struct');
end

% (1) estimator_mode
if ~isfield(cfg, 'estimator_mode')
    error('validate_pipeline_config:invalid', 'cfg.estimator_mode is missing');
end
allowed_estimator_modes = {'legacy', 'template_shadow', 'template_primary'};
if ~(ischar(cfg.estimator_mode) && ...
        any(strcmp(cfg.estimator_mode, allowed_estimator_modes)))
    error('validate_pipeline_config:invalid', ...
        'cfg.estimator_mode=%s not in {legacy,template_shadow,template_primary}', ...
        char(cfg.estimator_mode));
end

% (2) template_uncertainty_mode
if ~isfield(cfg, 'template_uncertainty_mode')
    error('validate_pipeline_config:invalid', ...
        'cfg.template_uncertainty_mode is missing');
end
allowed_uncertainty_modes = {'stub', 'lut'};
if ~(ischar(cfg.template_uncertainty_mode) && ...
        any(strcmp(cfg.template_uncertainty_mode, allowed_uncertainty_modes)))
    error('validate_pipeline_config:invalid', ...
        'cfg.template_uncertainty_mode=%s not in {stub,lut}', ...
        char(cfg.template_uncertainty_mode));
end

% (3) report_mode
if ~isfield(cfg, 'report_mode')
    error('validate_pipeline_config:invalid', 'cfg.report_mode is missing');
end
allowed_report_modes = {'simulation', 'measurement'};
if ~(ischar(cfg.report_mode) && ...
        any(strcmp(cfg.report_mode, allowed_report_modes)))
    error('validate_pipeline_config:invalid', ...
        'cfg.report_mode=%s not in {simulation,measurement}', ...
        char(cfg.report_mode));
end

% (4) template_primary_patterns
if ~isfield(cfg, 'template_primary_patterns')
    error('validate_pipeline_config:invalid', ...
        'cfg.template_primary_patterns is missing');
end
if ~iscell(cfg.template_primary_patterns)
    error('validate_pipeline_config:invalid', ...
        'cfg.template_primary_patterns must be a cell array');
end
valid_pattern_names = {'A1', 'A2', 'A3', 'A4', 'B1', 'B2', 'B3', 'B4', 'B5'};
for ii = 1:numel(cfg.template_primary_patterns)
    pn = cfg.template_primary_patterns{ii};
    if ~(ischar(pn) && any(strcmp(pn, valid_pattern_names)))
        error('validate_pipeline_config:invalid', ...
            'cfg.template_primary_patterns{%d}=%s not in {A1..A4,B1..B5}', ...
            ii, num2str(pn));
    end
end

% (5) use_pattern_z_acceptance
if ~isfield(cfg, 'use_pattern_z_acceptance')
    error('validate_pipeline_config:invalid', ...
        'cfg.use_pattern_z_acceptance is missing');
end
if ~(islogical(cfg.use_pattern_z_acceptance) && ...
        isscalar(cfg.use_pattern_z_acceptance))
    error('validate_pipeline_config:invalid', ...
        'cfg.use_pattern_z_acceptance must be a logical scalar');
end

% (6) template_primary 模式下白名单不能为空, 否则该模式没意义
if strcmp(cfg.estimator_mode, 'template_primary') ...
        && isempty(cfg.template_primary_patterns)
    error('validate_pipeline_config:invalid', ...
        ['cfg.estimator_mode=template_primary requires non-empty ', ...
         'cfg.template_primary_patterns']);
end

% (7) acceptance 表只在模板路径下有意义
if cfg.use_pattern_z_acceptance && strcmp(cfg.estimator_mode, 'legacy')
    error('validate_pipeline_config:invalid', ...
        ['cfg.use_pattern_z_acceptance=true is incompatible with ', ...
         'cfg.estimator_mode=legacy (acceptance gating requires template path)']);
end

% (8) (Task 4B) template_default_kappa: scalar > 0, finite
check_positive_finite_scalar(cfg, 'template_default_kappa', true);

% (9) (Task 4B) template_default_sigma_mc_floor_pix: scalar >= 0, finite
check_nonneg_finite_scalar(cfg, 'template_default_sigma_mc_floor_pix');

% (10) (Task 4B) template_default_sigma_model_pix: scalar >= 0, finite
check_nonneg_finite_scalar(cfg, 'template_default_sigma_model_pix');

% (11) (Task 5C) template_uncertainty_lut_path: non-empty char (路径)
if ~isfield(cfg, 'template_uncertainty_lut_path')
    error('validate_pipeline_config:invalid', ...
        'cfg.template_uncertainty_lut_path is missing');
end
p = cfg.template_uncertainty_lut_path;
if ~((ischar(p) || (isstring(p) && isscalar(p))) && ~isempty(char(p)))
    error('validate_pipeline_config:invalid', ...
        'cfg.template_uncertainty_lut_path must be a non-empty char path');
end

end


function check_positive_finite_scalar(cfg, fname, strict_positive)
if ~isfield(cfg, fname)
    error('validate_pipeline_config:invalid', ...
        'cfg.%s is missing', fname);
end
v = cfg.(fname);
if ~(isnumeric(v) && isscalar(v) && isfinite(v))
    error('validate_pipeline_config:invalid', ...
        'cfg.%s must be a finite numeric scalar', fname);
end
if strict_positive && v <= 0
    error('validate_pipeline_config:invalid', ...
        'cfg.%s = %g must be > 0', fname, v);
end
end


function check_nonneg_finite_scalar(cfg, fname)
if ~isfield(cfg, fname)
    error('validate_pipeline_config:invalid', ...
        'cfg.%s is missing', fname);
end
v = cfg.(fname);
if ~(isnumeric(v) && isscalar(v) && isfinite(v))
    error('validate_pipeline_config:invalid', ...
        'cfg.%s must be a finite numeric scalar', fname);
end
if v < 0
    error('validate_pipeline_config:invalid', ...
        'cfg.%s = %g must be >= 0', fname, v);
end
end
