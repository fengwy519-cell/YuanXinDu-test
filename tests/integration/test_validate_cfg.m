function test_validate_cfg(output_dir_base)
% test_validate_cfg  单测 validate_cfg
%
% 测试:
%   T1: 默认 cfg 应通过
%   T2: 缺字段应 error('validate_cfg:invalid', ...)
%   T3: 字段类型错应 error
%   T4: M_dimless = 0 应 error
%   T5: z_nominal_mm 不含 0 应 error
%   T6: A2_R_um 非递增应 error
%   T7: sigma_mean_combine_str 非法应 error
%   T8: stage_runout_mode_str 非法应 error
%   T9: 负数字段应 error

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
ensure_output_dir(output_dir_base, 'test_validate_cfg');

% T1: 默认通过
cfg = cfg_default();
[ok, msg] = validate_cfg(cfg);
assert(ok, sprintf('T1 default should pass: %s', msg));

% T2: 缺字段
cfg2 = rmfield(cfg, 'p_um_per_pix');
expect_invalid(cfg2, 'T2 missing field');

% T3: 类型错 (M_dimless 非数值)
cfg3 = cfg;
cfg3.M_dimless = 'abc';
expect_invalid(cfg3, 'T3 type error');

% T4: M_dimless = 0
cfg4 = cfg;
cfg4.M_dimless = 0;
expect_invalid(cfg4, 'T4 M=0');

% T5: z_nominal_mm 不含 0
cfg5 = cfg;
cfg5.z_nominal_mm = [-1, -0.5, 0.5, 1];
expect_invalid(cfg5, 'T5 no zero in z');

% T6: A2_R_um 非递增
cfg6 = cfg;
cfg6.A2_R_um = [15.6, 31.3, 62.5, 70.3, 117.2, 250, 121.1];
expect_invalid(cfg6, 'T6 A2_R not increasing');

% T7: sigma_mean_combine_str 非法
cfg7 = cfg;
cfg7.sigma_mean_combine_str = 'mean';
expect_invalid(cfg7, 'T7 bad sigma mode');

% T8: stage_runout_mode_str 非法
cfg8 = cfg;
cfg8.stage_runout_mode_str = 'subtracted';
expect_invalid(cfg8, 'T8 bad stage mode');

% T9: NA_obj > 1
cfg9 = cfg;
cfg9.NA_obj_dimless = 1.5;
expect_invalid(cfg9, 'T9 NA out of range');

% T10: paired weight > 1
cfg10 = cfg;
cfg10.fit_paired_weight_factor = 1.5;
expect_invalid(cfg10, 'T10 paired weight > 1');

% T11: paired max <= min
cfg11 = cfg;
cfg11.fit_paired_max_gap_pix = cfg11.fit_paired_min_gap_pix - 0.1;
expect_invalid(cfg11, 'T11 paired max<min');

% T12: 种子非 uint32
cfg12 = cfg;
cfg12.run_seed = 12345;  % double, 非 uint32
expect_invalid(cfg12, 'T12 seed not uint32');

% T13: output_dir_base 空
cfg13 = cfg;
cfg13.output_dir_base = '';
expect_invalid(cfg13, 'T13 empty output_dir_base');

fprintf('test_validate_cfg: PASSED (13 sub-tests)\n');

end


function expect_invalid(cfg, label)
% 期待 validate_cfg 抛出 validate_cfg:invalid
threw = false;
try
    validate_cfg(cfg);
catch ME
    threw = true;
    assert(strcmp(ME.identifier, 'validate_cfg:invalid'), ...
        sprintf('%s: wrong identifier %s', label, ME.identifier));
end
assert(threw, sprintf('%s: should have thrown', label));
end
