function results = run_named_tests(test_names, verbose, title_str)
% run_named_tests  跑一组命名测试 (feval 每个), 打印 PASS/FAIL 汇总, 返回结果数组。
% 供 code_test() (核心子集) 与 run_all_tests() (全量自动发现) 共用, 避免重复逻辑。

if nargin < 2 || isempty(verbose), verbose = true; end
if nargin < 3, title_str = 'tests'; end

n = numel(test_names);
results = repmat(struct('name', '', 'passed', false, 'elapsed_s', NaN, 'err_msg', ''), n, 1);

if verbose
    fprintf('\n========================================\n');
    fprintf('  %s (%d tests)\n', title_str, n);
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
        fprintf('  [%s] %-42s (%.2fs)\n', status, results(i).name, results(i).elapsed_s);
        if ~results(i).passed
            fprintf('         -> %s\n', results(i).err_msg);
        end
    end
    fprintf('========================================\n\n');
end
end
