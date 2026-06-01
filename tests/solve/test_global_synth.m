function test_global_synth(output_dir_base)
% test_global_synth  global_synth 单测
%
% T1: 单 feature 单 round, theta_raw_max 正确
% T2: 多 feature 单 round, theta_raw_max 取最大
% T3: 部分 round qc fail, 删除后正常聚合
% T4: 全部 qc fail, verdict='NO_VALID_FEATURE'
% T5: theta_raw + U_raw_k2 ≤ spec → PASS
% T6: theta_raw + U_raw_k2 > spec → FAIL_OR_DISPUTE
% T7: 多 round, u_rep_* = std(theta_rounds)
% T8: 单 round, u_rep_* = 0

this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(fileparts(pwd));
else
    proj_root = fileparts(fileparts(fileparts(this_file)));
end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

if nargin < 1
    output_dir_base = 'output/test_artifacts';
end
ensure_output_dir(output_dir_base, 'test_global_synth');

cfg = cfg_default();

% --- T1: 单 feature 单 round ---
f1 = make_mock_fres('T3', 1, 1, 'object', 0.05, 0.05);
% theta_raw ≈ hypot(0.05, 0.05) ≈ 0.0707
summary1 = global_synth(f1, cfg);
assert(numel(summary1.per_feature) == 1, 'T1 should have 1 feature');
assert(abs(summary1.theta_raw_max_mrad - hypot(0.05, 0.05)) < 1e-12, ...
    sprintf('T1 theta_max=%.4f', summary1.theta_raw_max_mrad));

% --- T2: 多 feature, 取最大 ---
f2a = make_mock_fres('T3', 1, 1, 'object', 0.03, 0.00);
f2b = make_mock_fres('T3', 2, 1, 'object', 0.10, 0.00);
f2c = make_mock_fres('T3', 3, 1, 'object', 0.05, 0.00);
f2 = [f2a, f2b, f2c];
summary2 = global_synth(f2, cfg);
assert(numel(summary2.per_feature) == 3, 'T2 should have 3 features');
assert(abs(summary2.theta_raw_max_mrad - 0.10) < 1e-12, ...
    sprintf('T2 theta_max=%.4f expected 0.10', summary2.theta_raw_max_mrad));

% --- T3: 部分 round qc fail ---
f3a = make_mock_fres('T3', 1, 1, 'object', 0.10, 0.00);
f3b = make_mock_fres('T3', 1, 2, 'object', 0.11, 0.00);  % round_id=2
f3c = make_mock_fres('T3', 1, 3, 'object', 0.09, 0.00);
f3c.qc_pass = false;
f3c.qc_reason = 'rms_too_large';
f3 = [f3a, f3b, f3c];
summary3 = global_synth(f3, cfg);
assert(numel(summary3.per_feature) == 1, 'T3 should have 1 feature (same id)');
assert(summary3.per_feature(1).n_rounds_used == 2, ...
    sprintf('T3 n_rounds_used=%d expected 2', summary3.per_feature(1).n_rounds_used));

% --- T4: 全部 qc fail ---
f4 = f3c;
summary4 = global_synth(f4, cfg);
assert(strcmp(summary4.verdict_mode_str, 'NO_VALID_FEATURE'), ...
    sprintf('T4 verdict=%s expected NO_VALID_FEATURE', summary4.verdict_mode_str));

% --- T5: PASS ---
% theta = 0.05, U_raw_k2 small → < 0.20 spec
f5 = make_mock_fres('T3', 1, 1, 'object', 0.05, 0.00);
summary5 = global_synth(f5, cfg);
assert(strcmp(summary5.verdict_mode_str, 'PASS'), ...
    sprintf('T5 verdict=%s expected PASS', summary5.verdict_mode_str));

% --- T6: FAIL_OR_DISPUTE (theta > spec) ---
f6 = make_mock_fres('T3', 1, 1, 'object', 0.25, 0.00);  % > 0.20
summary6 = global_synth(f6, cfg);
assert(strcmp(summary6.verdict_mode_str, 'FAIL_OR_DISPUTE'), ...
    sprintf('T6 verdict=%s expected FAIL_OR_DISPUTE', summary6.verdict_mode_str));

% --- T7: 多 round u_rep ---
f7a = make_mock_fres('T3', 1, 1, 'object', 0.10, 0.00);
f7b = make_mock_fres('T3', 1, 2, 'object', 0.11, 0.00);
f7c = make_mock_fres('T3', 1, 3, 'object', 0.09, 0.00);
f7 = [f7a, f7b, f7c];
summary7 = global_synth(f7, cfg);
% std([0.10, 0.11, 0.09]) = 0.01
expected_urep_x = std([0.10, 0.11, 0.09]);
got_urep_x = summary7.per_feature(1).u_rep_x_mrad;
assert(abs(got_urep_x - expected_urep_x) < 1e-12, ...
    sprintf('T7 u_rep_x=%.5f expected %.5f', got_urep_x, expected_urep_x));

% --- T8: 单 round u_rep = 0 ---
f8 = make_mock_fres('T3', 1, 1, 'object', 0.10, 0.00);
summary8 = global_synth(f8, cfg);
assert(summary8.per_feature(1).u_rep_x_mrad == 0, ...
    sprintf('T8 u_rep_x=%.5f expected 0', summary8.per_feature(1).u_rep_x_mrad));

fprintf('test_global_synth: PASSED (8 sub-tests)\n');

end


function f = make_mock_fres(zone, feat, round_id, mode, theta_x, theta_y)
f = struct();
f.zone_id_str = zone;
f.feature_id  = feat;
f.round_id    = round_id;
f.test_mode_str = mode;
f.theta_x_raw_mrad = theta_x;
f.theta_y_raw_mrad = theta_y;
f.theta_raw_mrad = hypot(theta_x, theta_y);
f.k_x_pix_per_mm = NaN;
f.k_y_pix_per_mm = NaN;
f.u_kx_pix_per_mm = 1e-4;
f.u_ky_pix_per_mm = 1e-4;
f.rms_resid_u_pix = 0.01;
f.rms_resid_v_pix = 0.01;
f.max_abs_resid_u_pix = 0.02;
f.max_abs_resid_v_pix = 0.02;
f.chi2_red_u = 1.0;
f.chi2_red_v = 1.0;
f.z_used_mm  = [-1; -0.5; 0; 0.5; 1];
f.Szz_used_mm2 = 2.5;
f.N_z_used = 5;
f.z_balance_warning = false;
f.u_mean_used_pix = zeros(5, 1);
f.v_mean_used_pix = zeros(5, 1);
f.u_fitted_pix = zeros(5, 1);
f.v_fitted_pix = zeros(5, 1);
f.resid_u_pix = zeros(5, 1);
f.resid_v_pix = zeros(5, 1);
f.qc_pass = true;
f.qc_reason = 'ok';
end
