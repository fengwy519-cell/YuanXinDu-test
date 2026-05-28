function test_classify_nominal_acceptance(test_output_dir_base)
% test_classify_nominal_acceptance  (Task 5C) classify_nominal_acceptance 单测
%
% 6 sub-test, <1s. 不涉及拟合, 全部合成 cov_entry.
%
%   T1  cov ∈ [0.63, 0.75] 两轴      → Pass
%   T2  cov 一轴在 [0.63, 0.75] 一轴在 [0.50, 0.85] 内 → LowWeight
%   T3  cov 出 [0.50, 0.85] (其中一轴) → Reject
%   T4  insufficient_samples=true     → Reject (优先于 coverage)
%   T5  error_rate > 0.20             → Reject
%   T6  coverage NaN (低样本未触发 flag) → unknown

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'classify_nominal_acceptance');

    base = make_base_entry();

    % T1
    c1 = base; c1.coverage_1sigma_u = 0.68; c1.coverage_1sigma_v = 0.71;
    [cls, reason] = classify_nominal_acceptance(c1);
    assert(strcmp(cls, 'Pass'), 'T1: expected Pass, got %s', cls);
    assert(isempty(reason), 'T1: Pass reason should be empty');
    fprintf('  T1 in Pass band:       cls=%s  PASS\n', cls);

    % T2
    c2 = base; c2.coverage_1sigma_u = 0.68; c2.coverage_1sigma_v = 0.80;
    [cls, reason] = classify_nominal_acceptance(c2);
    assert(strcmp(cls, 'LowWeight'), 'T2: expected LowWeight, got %s', cls);
    assert(~isempty(reason), 'T2: reason should explain');
    fprintf('  T2 LowWeight (v=0.80): cls=%s reason=%s  PASS\n', cls, reason);

    % T3
    c3 = base; c3.coverage_1sigma_u = 0.30; c3.coverage_1sigma_v = 0.65;
    [cls, ~] = classify_nominal_acceptance(c3);
    assert(strcmp(cls, 'Reject'), 'T3: expected Reject (cov<0.5), got %s', cls);
    fprintf('  T3 Reject (u=0.30):    cls=%s  PASS\n', cls);

    % T4 (insufficient overrides good coverage)
    c4 = base; c4.coverage_1sigma_u = 0.68; c4.coverage_1sigma_v = 0.68;
    c4.insufficient_samples = true; c4.n_seeds_used = uint32(3);
    [cls, reason] = classify_nominal_acceptance(c4);
    assert(strcmp(cls, 'Reject'), 'T4: insufficient should override to Reject, got %s', cls);
    assert(~isempty(strfind(reason, 'insufficient')), 'T4: reason should mention insufficient');
    fprintf('  T4 insufficient overrides: cls=%s reason=%s  PASS\n', cls, reason);

    % T5 (error_rate overrides good coverage)
    c5 = base; c5.coverage_1sigma_u = 0.68; c5.coverage_1sigma_v = 0.68;
    c5.error_rate = 0.25;
    [cls, reason] = classify_nominal_acceptance(c5);
    assert(strcmp(cls, 'Reject'), 'T5: error_rate should override to Reject, got %s', cls);
    assert(~isempty(strfind(reason, 'error_rate')), 'T5: reason should mention error_rate');
    fprintf('  T5 error_rate override: cls=%s reason=%s  PASS\n', cls, reason);

    % T6 (NaN coverage → unknown)
    c6 = base; c6.coverage_1sigma_u = NaN; c6.coverage_1sigma_v = NaN;
    [cls, ~] = classify_nominal_acceptance(c6);
    assert(strcmp(cls, 'unknown'), 'T6: NaN should give unknown, got %s', cls);
    fprintf('  T6 NaN coverage:       cls=%s  PASS\n', cls);

    fprintf('test_classify_nominal_acceptance: PASSED (T1-T6)\n');

end


function c = make_base_entry()
% 默认: 充足样本, 无 error, coverage 待填.
c = struct( ...
    'pattern',                   'A3', ...
    'z_mm',                      0, ...
    'n_seeds_input',             uint32(100), ...
    'n_seeds_used',              uint32(100), ...
    'n_seeds_dropped_error',     uint32(0), ...
    'n_seeds_dropped_low_obs',   uint32(0), ...
    'insufficient_samples',      false, ...
    'bias_u_pix',                0, ...
    'bias_v_pix',                0, ...
    'std_u_pix',                 0.05, ...
    'std_v_pix',                 0.05, ...
    'rmse_u_pix',                0.05, ...
    'rmse_v_pix',                0.05, ...
    'mean_sigma_used_u_pix',     0.05, ...
    'mean_sigma_used_v_pix',     0.05, ...
    'coverage_1sigma_u',         0.68, ...
    'coverage_1sigma_v',         0.68, ...
    'coverage_2sigma_u',         0.95, ...
    'coverage_2sigma_v',         0.95, ...
    'kappa_u',                   1.0, ...
    'kappa_v',                   1.0, ...
    'mahal_method',              'sample_cov', ...
    'coverage_95_ellipse',       0.95, ...
    'low_obs_rate',              0, ...
    'error_rate',                0);
end
