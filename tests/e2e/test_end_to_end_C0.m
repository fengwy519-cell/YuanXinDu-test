function test_end_to_end_C0()
% test_end_to_end_C0  端到端 C0 case 验证 (噪声底)
%
% C0 定义: θ_x=0, θ_y=0, stage=0   验证算法噪声底
%   Pass: |θ_x_recovered| < 0.005 mrad 且 |θ_y_recovered| < 0.005 mrad
%
% 本测试是 run_validation_C0_C1_C4 的封装, 跑该 case 全部 3 个 seed,
% 数值断言 (不目视).
%
% 依赖: 仿真侧 simulate_A2_patch + 拟合侧 fit_A2_center.
% 若依赖不在 path, 测试以 informative warning 跳过, 不报错.

% 准备路径
this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(fileparts(pwd));
else
    proj_root = fileparts(fileparts(fileparts(this_file)));
end
addpath(fullfile(proj_root, 'cfg'));
addpath(genpath(fullfile(proj_root, 'src')));
addpath(fullfile(proj_root, 'viz'));
addpath(fullfile(proj_root, 'demos'));

% --- 外部依赖检查 ---
if exist('simulate_A2_patch', 'file') ~= 2
    warning('test_end_to_end_C0:skip', ...
        ['simulate_A2_patch.m not found on path. ', ...
         'Add simulation-side functions to MATLAB path then re-run. ', ...
         'TEST SKIPPED.']);
    return;
end
if exist('fit_A2_center', 'file') ~= 2
    warning('test_end_to_end_C0:skip', ...
        ['fit_A2_center.m not found on path. ', ...
         'Add fitting-side functions to MATLAB path then re-run. ', ...
         'TEST SKIPPED.']);
    return;
end

% --- 跑 C0/C1/C4 全套, 但只断言 C0 子集 ---
output_dir_base = fullfile(tempdir, 'ls_telecentricity_test_e2e_C0');
results = run_validation_C0_C1_C4(output_dir_base);

% 过滤 C0 结果
C0_mask = strcmp({results.case_name}, 'C0');
C0_results = results(C0_mask);

assert(numel(C0_results) >= 3, ...
    'test_end_to_end_C0: expected >= 3 seeds for C0, got %d', numel(C0_results));

% 逐个 seed 断言
for i = 1:numel(C0_results)
    r = C0_results(i);
    tx = r.recovered.theta_x_raw_mrad;
    ty = r.recovered.theta_y_raw_mrad;

    assert(~isnan(tx) && ~isnan(ty), ...
        'C0 seed %d: recovered theta is NaN', r.seed);

    assert(abs(tx) < 0.005, ...
        'C0 seed %d: |theta_x_recovered|=%.5f mrad exceeds noise floor 0.005', ...
        r.seed, abs(tx));
    assert(abs(ty) < 0.005, ...
        'C0 seed %d: |theta_y_recovered|=%.5f mrad exceeds noise floor 0.005', ...
        r.seed, abs(ty));

    assert(r.pass == true, ...
        'C0 seed %d: validation case marked NOT PASS', r.seed);
end

fprintf('test_end_to_end_C0: %d seeds PASSED (noise floor verified)\n', ...
    numel(C0_results));
end
