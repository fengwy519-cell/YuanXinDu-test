function results = run_all_tests(verbose)
% run_all_tests  统一跑全部测试: 静态检查 / 仿真 / 拟合 / 集成 / 端到端
%
% 用法:
%   run_all_tests()          % verbose = true (默认)
%   run_all_tests(false)     % 安静模式
%   results = run_all_tests();  % 返回结果 struct array
%
% 输出 results struct array, 每项含:
%   .name       测试函数名
%   .passed     logical
%   .elapsed_s  运行秒数
%   .err_msg    失败原因 (通过则为 '')

if nargin < 1, verbose = true; end

% 设置路径 (从 tests/ 回到项目根)
this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(pwd);
else
    proj_root = fileparts(fileparts(this_file));
end
addpath(fullfile(proj_root, 'cfg'));
addpath(genpath(fullfile(proj_root, 'src')));
addpath(genpath(fullfile(proj_root, 'tests')));
addpath(fullfile(proj_root, 'demos'));
addpath(fullfile(proj_root, 'viz'));
addpath(fullfile(proj_root, 'octave_compat'));

% Octave 兼容
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image;  catch, end
    try, pkg load signal; catch, end
    addpath(fullfile(proj_root, 'octave_compat'), '-begin');
    try, graphics_toolkit('gnuplot'); catch, end
end

test_names = { ...
    'test_no_inv_usage', ...                % --- 静态检查 ---
    'test_compute_psf_sigma', ...           % --- 仿真侧 ---
    'test_simulate_A2_patch', ...
    'test_simulate_feature_patch_bit_exact', ... % 新增: A2 薄包装回归 + A 各类/B 渲染 sanity
    'test_huber_irls', ...                  % --- 拟合侧 ---
    'test_fit_background_plane', ...
    'test_extract_radial_edges', ...
    'test_fit_A2_center_V0', ...
    'test_fit_A2_center_V1', ...
    'test_fit_A2_center_V2', ...
    'test_fit_A2_center_V3', ...
    'test_fit_concentric_a_class', ...      % 新增: A1/A2/A3 通用同心圆拟合
    'test_fit_crosshair_center', ...        % 新增: B 类十字线拟合 + 兜底
    'test_template_rendering', ...          % Task 2: 模板渲染 + PSF 卷积 (shadow only)
    'test_ncc_initial_center', ...          % Task 2: NCC 粗定位 (shadow only)
    'test_fit_template_center', ...         % Task 3: template centroid fit (骨架 + 单元测试)
    'test_template_center_covariance', ...  % Task 4A: 2×2 协方差 + 解析/FD Jacobian
    'test_compute_sigma_used', ...          % Task 4B: sigma_used 公式 + LUT stub + validator
    'test_mc_harness_smoke', ...            % Task 5A: Nominal MC harness 烟测 (A4 小窗口)
    'test_mc_coverage', ...                 % Task 5B: coverage 统计公式 (合成 records)
    'test_template_uncertainty_lut_io', ... % Task 5C: LUT .mat write + lookup round-trip
    'test_classify_nominal_acceptance', ... % Task 5C: 分类 helper
    'test_apply_lut_calibration', ...       % Task 5D: post-κ self-validation
    'test_theta_slope_acceptance', ...      % Task 5E Step B: θ 零斜率 + chi2 验收 (合成)
    'test_validate_cfg', ...                % --- 集成侧单元测试 ---
    'test_validate_pipeline_config', ...    % Task 0: Pipeline 模式开关二次校验
    'test_frame_alias_truth', ...           % Task 1A: truth 注入 + fit/QC alias 三件套
    'test_zres_fres_truth', ...             % Task 1B: per_zpoint / per_feature_round truth 聚合
    'test_summary_json', ...                % Task 1C: summary.json 序列化 + 报告 alias
    'test_chinese_report', ...              % Task 1D: 中文 summary_ch.json + report_ch.md
    'test_per_zpoint', ...
    'test_per_feature_round', ...
    'test_compute_uncertainty', ...
    'test_global_synth', ...
    'test_combine_verdict', ...
    'test_run_pattern_telecentricity', ...  % 新增: 多 pattern 端到端 smoke
    'test_run_pattern_template_shadow', ... % Task 3 shadow 接入: bit-exact 不破坏 legacy
    'test_end_to_end_C0', ...               % --- 端到端 ---
    'test_end_to_end_C1', ...
    'test_end_to_end_C4', ...
};

n = numel(test_names);
results = repmat(struct('name','','passed',false,'elapsed_s',NaN,'err_msg',''), n, 1);

if verbose
    fprintf('\n========================================\n');
    fprintf('  LS Telecentricity — All Tests (%d)\n', n);
    fprintf('========================================\n\n');
end

for i = 1:n
    name = test_names{i};
    results(i).name = name;
    t0 = tic;
    if verbose, fprintf('[%2d/%2d] %s ...\n', i, n, name); end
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
        fprintf('  [%s] %-35s (%.2fs)\n', status, results(i).name, results(i).elapsed_s);
        if ~results(i).passed
            fprintf('         -> %s\n', results(i).err_msg);
        end
    end
    fprintf('========================================\n\n');
end

if n_fail > 0 && nargout == 0
    error('run_all_tests:failures', '%d test(s) failed', n_fail);
end
end
