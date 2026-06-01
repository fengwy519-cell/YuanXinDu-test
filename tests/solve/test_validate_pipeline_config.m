function test_validate_pipeline_config(output_dir_base)
% test_validate_pipeline_config  单测 validate_pipeline_config (Task 0)
%
% 测试:
%   T1  : 默认 cfg 应通过, 默认 estimator_mode='legacy'
%   T2  : 非法 estimator_mode 应 error
%   T3  : 非法 template_uncertainty_mode 应 error
%   T4  : 非法 report_mode 应 error
%   T5  : template_primary_patterns 非 cell 应 error
%   T6  : template_primary_patterns 元素不在白名单应 error
%   T7  : use_pattern_z_acceptance 非 logical scalar 应 error
%   T8  : estimator_mode=template_primary + 空 template_primary_patterns 应 error
%   T9  : (Task 7) use_pattern_z_acceptance=true + estimator_mode=legacy 现合法, 应通过
%   T10 : cfg 不是 struct 应 error
%   T11 : 合法的 template_shadow + 空 patterns + acceptance=false 应通过
%   T12 : 合法的 template_primary + 非空 patterns + acceptance=true 应通过

this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(fileparts(pwd));
else
    proj_root = fileparts(fileparts(fileparts(this_file)));
end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

if nargin < 1
    output_dir_base = 'output/test_artifacts';
end
ensure_output_dir(output_dir_base, 'test_validate_pipeline_config');

% T1: 默认通过, 检查默认值
cfg = cfg_default();
cfg_out = validate_pipeline_config(cfg);
assert(strcmp(cfg_out.estimator_mode, 'legacy'), ...
    'T1: default estimator_mode should be legacy');
assert(strcmp(cfg_out.template_uncertainty_mode, 'stub'), ...
    'T1: default template_uncertainty_mode should be stub');
assert(strcmp(cfg_out.report_mode, 'simulation'), ...
    'T1: default report_mode should be simulation');
assert(iscell(cfg_out.template_primary_patterns) ...
    && isempty(cfg_out.template_primary_patterns), ...
    'T1: default template_primary_patterns should be empty cell');
assert(islogical(cfg_out.use_pattern_z_acceptance) ...
    && ~cfg_out.use_pattern_z_acceptance, ...
    'T1: default use_pattern_z_acceptance should be false');

% T2: 非法 estimator_mode
cfg2 = cfg;
cfg2.estimator_mode = 'fancy';
expect_invalid(cfg2, 'T2 bad estimator_mode');

% T3: 非法 template_uncertainty_mode
cfg3 = cfg;
cfg3.template_uncertainty_mode = 'cached';
expect_invalid(cfg3, 'T3 bad template_uncertainty_mode');

% T4: 非法 report_mode
cfg4 = cfg;
cfg4.report_mode = 'production';
expect_invalid(cfg4, 'T4 bad report_mode');

% T5: template_primary_patterns 非 cell
cfg5 = cfg;
cfg5.template_primary_patterns = 'A3';
expect_invalid(cfg5, 'T5 template_primary_patterns not cell');

% T6: template_primary_patterns 含未知 pattern
cfg6 = cfg;
cfg6.template_primary_patterns = {'A3', 'C7'};
expect_invalid(cfg6, 'T6 unknown pattern in whitelist');

% T7: use_pattern_z_acceptance 非 logical scalar
cfg7 = cfg;
cfg7.use_pattern_z_acceptance = 1;
expect_invalid(cfg7, 'T7 use_pattern_z_acceptance must be logical');

% T8: template_primary + empty whitelist
cfg8 = cfg;
cfg8.estimator_mode = 'template_primary';
cfg8.template_primary_patterns = {};
expect_invalid(cfg8, 'T8 template_primary needs non-empty whitelist');

% T9: (Task 7) acceptance=true + legacy 现在合法 (gate 为 estimator-无关的 cfg 驱动策略)
cfg9 = cfg;
cfg9.estimator_mode = 'legacy';
cfg9.use_pattern_z_acceptance = true;
cfg9_out = validate_pipeline_config(cfg9);
assert(cfg9_out.use_pattern_z_acceptance, 'T9: acceptance+legacy 应通过 (estimator-无关)');

% T10: cfg 不是 struct
expect_invalid('not a struct', 'T10 cfg not struct');

% T11: template_shadow + 空 patterns + acceptance=false 应通过
cfg11 = cfg;
cfg11.estimator_mode = 'template_shadow';
cfg11.template_primary_patterns = {};
cfg11.use_pattern_z_acceptance = false;
cfg11_out = validate_pipeline_config(cfg11);
assert(strcmp(cfg11_out.estimator_mode, 'template_shadow'), ...
    'T11: should accept template_shadow');

% T12: template_primary + 非空 patterns + acceptance=true 应通过
cfg12 = cfg;
cfg12.estimator_mode = 'template_primary';
cfg12.template_primary_patterns = {'A3', 'A4', 'B1'};
cfg12.use_pattern_z_acceptance = true;
cfg12_out = validate_pipeline_config(cfg12);
assert(strcmp(cfg12_out.estimator_mode, 'template_primary'), ...
    'T12: should accept template_primary with whitelist');
assert(cfg12_out.use_pattern_z_acceptance, ...
    'T12: should keep use_pattern_z_acceptance=true');

% T13: (Task 5C) template_uncertainty_lut_path
%   13a 默认非空 char
assert(isfield(cfg, 'template_uncertainty_lut_path'), ...
    'T13a: cfg.template_uncertainty_lut_path missing');
assert(ischar(cfg.template_uncertainty_lut_path) ...
    && ~isempty(cfg.template_uncertainty_lut_path), ...
    'T13a: default path should be non-empty char');
%   13b 空字符 → invalid
cfg13a = cfg; cfg13a.template_uncertainty_lut_path = '';
expect_invalid(cfg13a, 'T13b empty lut_path');
%   13c 非 char → invalid
cfg13b = cfg; cfg13b.template_uncertainty_lut_path = 42;
expect_invalid(cfg13b, 'T13c non-char lut_path');
%   13d 字段缺失 → invalid
cfg13c = cfg; cfg13c = rmfield(cfg13c, 'template_uncertainty_lut_path');
expect_invalid(cfg13c, 'T13d missing lut_path');

fprintf('test_validate_pipeline_config: PASSED (13 sub-tests)\n');

end


function expect_invalid(cfg_or_other, label)
% 期待 validate_pipeline_config 抛出 validate_pipeline_config:invalid
threw = false;
try
    validate_pipeline_config(cfg_or_other);
catch ME
    threw = true;
    assert(strcmp(ME.identifier, 'validate_pipeline_config:invalid'), ...
        sprintf('%s: wrong identifier %s', label, ME.identifier));
end
assert(threw, sprintf('%s: should have thrown', label));
end
