function test_end_to_end_C1()
% test_end_to_end_C1  端到端 C1 case 验证 (信号反算)
%
% C1 定义: θ_x_obj_truth=+0.10 mrad, θ_y_obj_truth=0, stage=0
%   Pass: |θ_x_recovered - 0.10| < 0.01 mrad 且 |θ_y_recovered| < 0.005 mrad
%
% 验证 v0.1.1 远心度公式
%     object-side: θ_x_mrad = (p_um_per_pix / M_dimless) * k_x_pix_per_mm
% 链路正确性 (符号和幅度).
%
% 依赖: simulate_A2_patch + fit_A2_center, 缺失时跳过.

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
    warning('test_end_to_end_C1:skip', ...
        ['simulate_A2_patch.m not found on path. ', ...
         'Add simulation-side functions to MATLAB path then re-run. ', ...
         'TEST SKIPPED.']);
    return;
end
if exist('fit_A2_center', 'file') ~= 2
    warning('test_end_to_end_C1:skip', ...
        ['fit_A2_center.m not found on path. ', ...
         'Add fitting-side functions to MATLAB path then re-run. ', ...
         'TEST SKIPPED.']);
    return;
end

% --- 跑 C0/C1/C4 全套, 取 C1 ---
output_dir_base = fullfile(tempdir, 'ls_telecentricity_test_e2e_C1');
results = run_validation_C0_C1_C4(output_dir_base);

C1_mask = strcmp({results.case_name}, 'C1');
C1_results = results(C1_mask);

assert(numel(C1_results) >= 3, ...
    'test_end_to_end_C1: expected >= 3 seeds for C1, got %d', numel(C1_results));

theta_x_truth_mrad = 0.10;
tol_signal_mrad    = 0.01;
tol_orthogonal_mrad = 0.005;

for i = 1:numel(C1_results)
    r = C1_results(i);
    tx = r.recovered.theta_x_raw_mrad;
    ty = r.recovered.theta_y_raw_mrad;

    assert(~isnan(tx) && ~isnan(ty), ...
        'C1 seed %d: recovered theta is NaN', r.seed);

    assert(abs(tx - theta_x_truth_mrad) < tol_signal_mrad, ...
        ['C1 seed %d: |theta_x - truth| = |%.5f - %.5f| = %.5f mrad ', ...
         'exceeds tolerance %.3f'], ...
        r.seed, tx, theta_x_truth_mrad, abs(tx - theta_x_truth_mrad), ...
        tol_signal_mrad);

    assert(abs(ty) < tol_orthogonal_mrad, ...
        'C1 seed %d: |theta_y|=%.5f mrad exceeds orthogonal tolerance %.3f', ...
        r.seed, abs(ty), tol_orthogonal_mrad);

    assert(r.pass == true, ...
        'C1 seed %d: validation case marked NOT PASS', r.seed);
end

fprintf('test_end_to_end_C1: %d seeds PASSED (signal recovery verified)\n', ...
    numel(C1_results));
end
