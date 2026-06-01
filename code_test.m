function results = code_test(verbose)
% code_test  核心回归: 只跑保护"交付物正确性 + 可打包性"的承重测试 (★) + 基础守护。
%
% 用法:  code_test()   /   code_test(false)   /   results = code_test();
%
% 设计哲学 (这就是每个测试"在验证什么"):
%   默认只跑核心 —— 跑通=交付物的关键保证都成立。legacy 边缘法部件 / 报告序列化 /
%   truth-glue / 图像级 smoke 等非核心测试在 tests/_legacy/, 用 run_all_tests() 跑全部。
%   每个测试守护的保证见 tests/README.md。
%
%   注: 本机 Octave 缺 datetime/optimoptions/normxcorr2 等 MATLAB 内建, 故 Octave 下
%   部分测试报"undefined"属环境差异 (非算法 bug); 干净绿在 MATLAB R2020a+。

if nargin < 1, verbose = true; end
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = pwd; else, proj_root = fileparts(this_file); end
addpath(genpath(fullfile(proj_root, 'solve')));
addpath(genpath(fullfile(proj_root, 'simulate')));
addpath(genpath(fullfile(proj_root, 'reliability')));
addpath(genpath(fullfile(proj_root, 'tests')));
addpath(fullfile(proj_root, 'demos'));
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image;  catch, end
    try, pkg load signal; catch, end
    addpath(fullfile(proj_root, 'simulate', 'octave_compat'), '-begin');
    try, graphics_toolkit('gnuplot'); catch, end
end

test_names = { ...
    'test_no_inv_usage', ...                  % 全局: 禁 inv() 静态守护
    ... % ---------- solve/ : 交付物正确性 ----------
    'test_compute_psf_sigma', ...             % PSF σ 公式 (拟合/仿真共用的物理)
    'test_template_center_covariance', ...    % ★ σ_fit = Schur 2×2 协方差 (U 的源头)
    'test_fit_template_center', ...           % ★ 模板拟合精度 / 收敛
    'test_compute_sigma_used', ...            % 保守 σ_used = max(...) 合成
    'test_per_zpoint', ...                    % ★ N 帧聚合 + N_eff + 3σ trim
    'test_per_feature_round', ...             % ★ WLS 斜率 + u(k) + √chi2 缩放 (θ 与 U 核心)
    'test_compute_uncertainty', ...           % ★ k=2 RSS 预算合成
    'test_global_synth', ...                  % 跨 round 聚合 + worst-feature 选取
    'test_combine_verdict', ...               % ★ 护带判定 θ+U≤spec
    'test_validate_cfg', ...                  % cfg 完整性
    'test_validate_pipeline_config', ...      % 模式开关二次校验
    'test_e2e_theta_recovery', ...            % ★ 端到端 θ-恢复 + 护带判定 (链路级)
    'test_solve_standalone', ...              % solve/ 可独立打包守护 (无外部依赖)
    ... % ---------- simulate/ ----------
    'test_run_pattern_template_shadow', ...   % ★ legacy 路径 bit-exact 不被破坏
    'test_pattern_z_acceptance', ...          % Task 7: pattern×z 验收门分类规则
    ... % ---------- reliability/ ----------
    'test_validate_nominal_deliverable', ...  % ★ κ_θ_real: 交付物 U(θ) 诚实性口径
    'test_mc_harness_smoke', ...              % MC harness 产出 records (字段/确定性)
    'test_precision_metrics', ...             % 分层精度提取 (L1 单帧 / L2 单Z)
};

results = run_named_tests(test_names, verbose, 'code_test — 核心回归');

if sum(~[results.passed]) > 0 && nargout == 0
    error('code_test:failures', '%d test(s) failed', sum(~[results.passed]));
end
end
