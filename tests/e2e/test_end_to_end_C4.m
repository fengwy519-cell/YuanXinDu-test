function test_end_to_end_C4()
% test_end_to_end_C4  端到端 C4 case 验证 (stage runout 真值, included_in_apparent)
%
% C4 定义: θ_x_obj_truth=0, truth.stage_apparent_x_mrad=0.10
%   v0.1.1 stage_runout_mode_str='included_in_apparent', 算法不剔除 stage runout.
%   因此 apparent (即测得的 theta_x_raw_mrad) 应该 ≈ 0.10 mrad.
%   Pass: |theta_x_recovered - 0.10| < 0.02 mrad
%
% 这是 v0.1.1 一项关键设计验证: stage_apparent_*_mrad (真值/真实物理效应)
% 与 cfg.u_stage_residual_*_mrad (不确定度/标定残差) 彻底分开 -
% C4 检验前者不被任何"自动扣除"逻辑误处理.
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
    warning('test_end_to_end_C4:skip', ...
        ['simulate_A2_patch.m not found on path. ', ...
         'Add simulation-side functions to MATLAB path then re-run. ', ...
         'TEST SKIPPED.']);
    return;
end
if exist('fit_A2_center', 'file') ~= 2
    warning('test_end_to_end_C4:skip', ...
        ['fit_A2_center.m not found on path. ', ...
         'Add fitting-side functions to MATLAB path then re-run. ', ...
         'TEST SKIPPED.']);
    return;
end

% --- 跑 C0/C1/C4 全套, 取 C4 ---
output_dir_base = fullfile(tempdir, 'ls_telecentricity_test_e2e_C4');
results = run_validation_C0_C1_C4(output_dir_base);

C4_mask = strcmp({results.case_name}, 'C4');
C4_results = results(C4_mask);

assert(numel(C4_results) >= 3, ...
    'test_end_to_end_C4: expected >= 3 seeds for C4, got %d', numel(C4_results));

stage_apparent_truth_mrad = 0.10;
tol_stage_mrad            = 0.02;

for i = 1:numel(C4_results)
    r = C4_results(i);
    tx = r.recovered.theta_x_raw_mrad;
    ty = r.recovered.theta_y_raw_mrad;

    assert(~isnan(tx) && ~isnan(ty), ...
        'C4 seed %d: recovered theta is NaN', r.seed);

    % 关键断言: theta_x_apparent 应 ≈ 0.10 (stage runout 进入 raw 测量)
    assert(abs(tx - stage_apparent_truth_mrad) < tol_stage_mrad, ...
        ['C4 seed %d: |theta_x_apparent - stage_truth| = ', ...
         '|%.5f - %.5f| = %.5f mrad exceeds tolerance %.3f. ', ...
         'This may indicate algorithm is wrongly subtracting stage runout.'], ...
        r.seed, tx, stage_apparent_truth_mrad, ...
        abs(tx - stage_apparent_truth_mrad), tol_stage_mrad);

    assert(r.pass == true, ...
        'C4 seed %d: validation case marked NOT PASS', r.seed);
end

fprintf('test_end_to_end_C4: %d seeds PASSED (stage runout included_in_apparent verified)\n', ...
    numel(C4_results));
end
