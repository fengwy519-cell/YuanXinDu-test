function test_pattern_z_acceptance(output_dir_base)
% test_pattern_z_acceptance — (Task 7) acceptance 门分类 lookup_pattern_z_acceptance 单测
%
% 守护什么: pattern×z 验收门的分类规则 (Reject/LowWeight/Pass) 与 cfg 一致、
%   优先级正确、cfg 默认值合理。纯逻辑 (无图像/优化器) → 秒级、Octave 可跑。
%   门在驱动里的接入 (Reject 跳 z / LowWeight 降权) 属集成路径, 由本机 MATLAB
%   跑 run_pattern_telecentricity(use_pattern_z_acceptance=true) 验证。

if nargin < 1, output_dir_base = 'output/test_artifacts'; end %#ok<NASGU>
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = fileparts(fileparts(pwd));
else, proj_root = fileparts(fileparts(fileparts(this_file))); end
addpath(genpath(fullfile(proj_root, 'solve')));
addpath(genpath(fullfile(proj_root, 'simulate')));

cfg = cfg_default();

% T1: 默认 reject A4 (任意 z)
for z = [-1.5 0 1.5]
    [c, r] = lookup_pattern_z_acceptance('A4', z, cfg);
    assert(strcmp(c, 'Reject'), sprintf('T1 A4@z=%.1f 应 Reject, 得 %s', z, c));
    assert(~isempty(strfind(r, 'reject')), 'T1 reason 应含 reject'); %#ok<STREMP>
end

% T2: 默认其他 pattern 全 Pass (含大 |z|)
for p = {'A1','A2','A3','B1','B3','B5'}
    [c, ~] = lookup_pattern_z_acceptance(p{1}, 1.5, cfg);
    assert(strcmp(c, 'Pass'), sprintf('T2 %s 默认应 Pass, 得 %s', p{1}, c));
end

% T3: 配置 LowWeight pattern + |z| 阈值
cfg2 = cfg;
cfg2.acceptance_lowweight_patterns = {'A3'};
cfg2.acceptance_lowweight_abs_z_mm = 1.0;
[c1, ~] = lookup_pattern_z_acceptance('A3', 0.5, cfg2);   % |z|<1 → Pass
[c2, ~] = lookup_pattern_z_acceptance('A3', 1.5, cfg2);   % |z|>=1 → LowWeight
assert(strcmp(c1, 'Pass'),      sprintf('T3 A3@0.5 应 Pass, 得 %s', c1));
assert(strcmp(c2, 'LowWeight'), sprintf('T3 A3@1.5 应 LowWeight, 得 %s', c2));

% T4: Reject 优先于 LowWeight
cfg3 = cfg;
cfg3.acceptance_reject_patterns    = {'A4'};
cfg3.acceptance_lowweight_patterns = {'A4'};
cfg3.acceptance_lowweight_abs_z_mm = 0;
[c, ~] = lookup_pattern_z_acceptance('A4', 1.5, cfg3);
assert(strcmp(c, 'Reject'), 'T4 Reject 应优先于 LowWeight');

% T5: cfg 默认值合理
assert(cfg.lowweight_sigma_multiplier > 1, 'T5 lowweight_sigma_multiplier 应 > 1');
assert(cfg.zero_slope_qc_threshold_mrad > 0 && ...
       cfg.zero_slope_qc_threshold_mrad < cfg.theta_spec_mrad, ...
       'T5 zero_slope 阈值应 ∈ (0, spec)');

fprintf('[PASS] test_pattern_z_acceptance: 5 sub-tests (Reject/Pass/LowWeight/优先级/默认值)\n');
end
