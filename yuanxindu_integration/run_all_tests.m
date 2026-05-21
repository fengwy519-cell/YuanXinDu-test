function results = run_all_tests(verbose)
% run_all_tests  跑全部集成侧单元测试 + 静态检查
%
% 用法:
%   run_all_tests()         % 默认 verbose=true
%   run_all_tests(false)    % 安静模式
%   results = run_all_tests();  % 返回结构数组
%
% 输出:
%   results   struct array, 每项含 name (test 文件名), passed (logical),
%             elapsed_s (秒), err_msg (失败原因, 通过则空)
%
% 测试列表:
%   1.  test_validate_cfg            cfg 完整性 / 类型校验
%   2.  test_per_zpoint              多帧聚合 + 四类 sigma
%   3.  test_per_feature_round       WLS QR 拟合 + 远心度换算
%   4.  test_compute_uncertainty     不确定度合成 + budget
%   5.  test_global_synth            多 round 聚合 + verdict
%   6.  test_combine_verdict         object/image verdict 组合 + 静态三元检查
%   7.  test_no_inv_usage            全项目禁 inv() 静态检查
%   8.  test_end_to_end_C0           噪声底 (依赖仿真/拟合侧, 缺失则跳过)
%   9.  test_end_to_end_C1           信号反算 (依赖仿真/拟合侧)
%   10. test_end_to_end_C4           stage runout 不被自动扣

if nargin < 1
    verbose = true;
end

% 准备路径
this_file = mfilename('fullpath');
proj_root = fileparts(this_file);
addpath(genpath(proj_root));

test_names = { ...
    'test_validate_cfg', ...
    'test_per_zpoint', ...
    'test_per_feature_round', ...
    'test_compute_uncertainty', ...
    'test_global_synth', ...
    'test_combine_verdict', ...
    'test_no_inv_usage', ...
    'test_end_to_end_C0', ...
    'test_end_to_end_C1', ...
    'test_end_to_end_C4' ...
};

n_tests = numel(test_names);
results = repmat(struct('name', '', 'passed', false, ...
                        'elapsed_s', NaN, 'err_msg', ''), n_tests, 1);

if verbose
    fprintf('\n========================================\n');
    fprintf('  LS Telecentricity Integration Tests\n');
    fprintf('  Running %d test files\n', n_tests);
    fprintf('========================================\n\n');
end

for i = 1:n_tests
    name = test_names{i};
    results(i).name = name;
    t_start = tic;

    if verbose
        fprintf('[%2d/%2d] %s ...\n', i, n_tests, name);
    end

    try
        feval(name);
        results(i).passed = true;
        results(i).err_msg = '';
    catch ME
        results(i).passed = false;
        results(i).err_msg = sprintf('%s: %s', ME.identifier, ME.message);
        if verbose
            fprintf('   FAILED: %s\n', results(i).err_msg);
        end
    end

    results(i).elapsed_s = toc(t_start);
end

n_passed = sum([results.passed]);
n_failed = n_tests - n_passed;

if verbose
    fprintf('\n========================================\n');
    fprintf('  Summary: %d passed, %d failed (of %d)\n', n_passed, n_failed, n_tests);
    fprintf('========================================\n');
    for i = 1:n_tests
        if results(i).passed
            status = 'PASS';
        else
            status = 'FAIL';
        end
        fprintf('  [%s] %-30s (%.2f s)\n', ...
            status, results(i).name, results(i).elapsed_s);
        if ~results(i).passed
            fprintf('         -> %s\n', results(i).err_msg);
        end
    end
    fprintf('========================================\n\n');
end

if n_failed > 0 && nargout == 0
    error('run_all_tests:failures', '%d test(s) failed', n_failed);
end
end
