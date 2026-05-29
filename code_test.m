function results = code_test(verbose)
% code_test  快速运行本轮修改 (Task 0 / 1A / 1B / 1C / 1D / 2 / 3 / 4A / 4B) 相关测试 + 关键回归
%
% 用法 (项目根目录下直接调):
%   code_test()           % verbose=true
%   code_test(false)      % 安静模式
%   results = code_test();
%
% 设计:
%   只跑与最近 commit 直接相关的 12 个测试, 总耗时 < 5 分钟.
%   想跑全部 30+ 个测试请用 run_all_tests().
%
% 覆盖矩阵:
%   Task 0 (pipeline 模式开关):
%     - test_validate_cfg              新字段 + 校验
%     - test_validate_pipeline_config  二次校验 12 sub-test
%   Task 1A (truth 注入 + alias 三件套):
%     - test_frame_alias_truth         16 sub-test
%   Task 1B (per_zpoint/per_feature_round truth 聚合):
%     - test_zres_fres_truth           16 sub-test
%   Task 1C (summary.json + 报告 alias):
%     - test_summary_json              9 sub-test
%   Task 1D (中文 summary_ch.json + report_ch.md):
%     - test_chinese_report            8 sub-test
%   Task 2 (模板渲染 + PSF + NCC 粗定位, shadow only, 不接主流程):
%     - test_template_rendering        10 sub-test
%     - test_ncc_initial_center        8 sub-test (含 6 个 NCC 误差断言)
%   Task 3 (template centroid fit, 骨架 + shadow 接入):
%     - test_fit_template_center       10 sub-test (含 QR / lsqnonlin / LM)
%     - test_run_pattern_template_shadow 7 sub-test (bit-exact 不破坏 legacy)
%   Task 4A (2×2 中心协方差, Schur complement + 解析/FD Jacobian):
%     - test_template_center_covariance 7 sub-test
%   Task 4B (sigma_used 公式 + LUT stub + cfg / validator):
%     - test_compute_sigma_used         8 sub-test
%   Task 5A (Nominal Monte Carlo harness 骨架):
%     - test_mc_harness_smoke           8 sub-test (preset/jobs/single fit/driver/determinism)
%   Task 5B (coverage 统计公式):
%     - test_mc_coverage                10 sub-test (schema/N(0,σ)/N(0,2σ)/bias/Mahalanobis/filters)
%   Task 5C (LUT .mat write + lookup round-trip):
%     - test_template_uncertainty_lut_io 10 sub-test (schema/classify/stub/fallback/hit/nearest-z/cache)
%     - test_classify_nominal_acceptance 6 sub-test (Pass/LowWeight/Reject/insufficient/error_rate/NaN)
%   回归 (验 isfield 兜底 + struct array 一致性不破):
%     - test_per_zpoint
%     - test_per_feature_round
%     - test_combine_verdict           (legacy verdict 路径不变)

if nargin < 1, verbose = true; end

this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = pwd;
else
    proj_root = fileparts(this_file);
end
addpath(fullfile(proj_root, 'cfg'));
addpath(genpath(fullfile(proj_root, 'src')));
addpath(genpath(fullfile(proj_root, 'tests')));
addpath(fullfile(proj_root, 'viz'));
addpath(fullfile(proj_root, 'demos'));

% Octave 兼容
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image;  catch, end
    try, pkg load signal; catch, end
    addpath(fullfile(proj_root, 'octave_compat'), '-begin');
    try, graphics_toolkit('gnuplot'); catch, end
end

test_names = { ...
    'test_validate_cfg', ...                % Task 0: cfg 新字段校验
    'test_validate_pipeline_config', ...    % Task 0: pipeline 模式二次校验
    'test_frame_alias_truth', ...           % Task 1A: helper 三件套 + 集成
    'test_zres_fres_truth', ...             % Task 1B: per_zpoint/per_feature_round
    'test_summary_json', ...                % Task 1C: summary.json + 报告 alias
    'test_chinese_report', ...              % Task 1D: 中文 summary_ch.json + report_ch.md
    'test_template_rendering', ...          % Task 2: 模板渲染 + PSF (shadow only)
    'test_ncc_initial_center', ...          % Task 2: NCC 粗定位 (shadow only)
    'test_fit_template_center', ...         % Task 3: template centroid fit (骨架 + 单元测试)
    'test_template_center_covariance', ...  % Task 4A: 2×2 协方差 (Schur complement) + 解析/FD Jacobian
    'test_compute_sigma_used', ...          % Task 4B: sigma_used 公式 + LUT stub + validator
    'test_mc_harness_smoke', ...            % Task 5A: Nominal MC harness 烟测 (A4 小窗口)
    'test_mc_coverage', ...                 % Task 5B: coverage 统计公式 (合成 records)
    'test_template_uncertainty_lut_io', ... % Task 5C: LUT .mat write + lookup round-trip
    'test_classify_nominal_acceptance', ... % Task 5C: Pass/LowWeight/Reject 分类公共 helper
    'test_apply_lut_calibration', ...       % Task 5D: post-κ self-validation (LUT 应用回 records)
    'test_theta_slope_acceptance', ...      % Task 5E Step B: θ 零斜率 + chi2 验收 (合成单测)
    'test_run_pattern_template_shadow', ... % Task 3 shadow 接入: bit-exact 不破坏 legacy
    'test_per_zpoint', ...                  % 回归: isfield 兜底 + 字段一致性
    'test_per_feature_round', ...           % 回归: 同上
    'test_combine_verdict', ...             % 回归: 旧 verdict 不变
};

n = numel(test_names);
results = repmat(struct('name','','passed',false,'elapsed_s',NaN,'err_msg',''), n, 1);

if verbose
    fprintf('\n========================================\n');
    fprintf('  code_test — Task 0 / 1A / 1B / 1C / 1D / 2 / 3 / 4A / 4B / 5A / 5B / 5C (%d tests)\n', n);
    fprintf('========================================\n\n');
end

for i = 1:n
    name = test_names{i};
    results(i).name = name;
    t0 = tic;
    if verbose, fprintf('[%d/%d] %s ...\n', i, n, name); end
    try
        feval(name);
        results(i).passed = true;
    catch ME
        results(i).passed = false;
        results(i).err_msg = sprintf('%s: %s', ME.identifier, ME.message);
        if verbose, fprintf('   FAILED: %s\n', results(i).err_msg); end
    end
    results(i).elapsed_s = toc(t0);
end

n_pass = sum([results.passed]);
n_fail = n - n_pass;
if verbose
    fprintf('\n========================================\n');
    fprintf('  %d passed, %d failed (of %d)\n', n_pass, n_fail, n);
    fprintf('========================================\n');
    for i = 1:n
        if results(i).passed, status = 'PASS'; else, status = 'FAIL'; end
        fprintf('  [%s] %-40s (%.2fs)\n', status, results(i).name, results(i).elapsed_s);
        if ~results(i).passed
            fprintf('         -> %s\n', results(i).err_msg);
        end
    end
    fprintf('========================================\n\n');
end

if n_fail > 0 && nargout == 0
    error('code_test:failures', '%d test(s) failed', n_fail);
end
end
