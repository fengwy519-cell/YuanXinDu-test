function test_compute_uncertainty(output_dir_base)
% test_compute_uncertainty  compute_uncertainty_raw 单测
%
% T1: object-side, k_x=-0.04, u_kx=0.001, sens=-2.5: u2_kx = 6.25e-6 mrad²
% T2: image-side, k_x=+0.04, u_kx=0.001, sens=+2.5: 同上
% T3: theta_raw 接近 0 → 保守合成 (= 分量和)
% T4: u_rep > 0, 正确叠加
% T5: stage_residual > 0, 正确叠加
% T6: budget_table 总和与单分量合成一致 (相对误差 < 1e-9)
% T7: 量级合理 (U_raw_k2 < 1 mrad)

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
ensure_output_dir(output_dir_base, 'test_compute_uncertainty');

cfg = cfg_default();

% --- T1: object-side ---
fres = make_mock_fres('object', -0.04, 0.001, 0, 0);
% theta_x = -2.5 * (-0.04) = 0.10 mrad
fres.theta_x_raw_mrad = -2.5 * (-0.04);
fres.theta_y_raw_mrad = 0;
fres.theta_raw_mrad   = abs(fres.theta_x_raw_mrad);
U = compute_uncertainty_raw(fres, cfg);
expected_u2_kx = (-2.5)^2 * 0.001^2;
assert(abs(U.u2_kx_term_mrad2 - expected_u2_kx) < 1e-12, ...
    sprintf('T1 u2_kx=%.3e expected %.3e', U.u2_kx_term_mrad2, expected_u2_kx));
assert(abs(expected_u2_kx - 6.25e-6) < 1e-12, ...
    sprintf('T1 expected_u2_kx=%.3e not 6.25e-6', expected_u2_kx));

% --- T2: image-side ---
fres2 = make_mock_fres('image', 0.04, 0.001, 0, 0);
fres2.theta_x_raw_mrad = 2.5 * 0.04;
fres2.theta_y_raw_mrad = 0;
fres2.theta_raw_mrad = abs(fres2.theta_x_raw_mrad);
U2 = compute_uncertainty_raw(fres2, cfg);
expected_u2_kx_img = 2.5^2 * 0.001^2;
assert(abs(U2.u2_kx_term_mrad2 - expected_u2_kx_img) < 1e-12, ...
    sprintf('T2 u2_kx=%.3e expected %.3e', U2.u2_kx_term_mrad2, expected_u2_kx_img));

% --- T3: theta_raw 近 0 → 保守合成 ---
fres3 = make_mock_fres('object', 1e-6, 0.001, 1e-6, 0.001);
fres3.theta_x_raw_mrad = 2.5e-6;
fres3.theta_y_raw_mrad = 2.5e-6;
fres3.theta_raw_mrad = hypot(fres3.theta_x_raw_mrad, fres3.theta_y_raw_mrad);
U3 = compute_uncertainty_raw(fres3, cfg);
expected_u2_total = U3.u2_theta_x_raw_mrad2 + U3.u2_theta_y_raw_mrad2;
assert(abs(U3.u2_theta_raw_mrad2 - expected_u2_total) < 1e-15, ...
    sprintf('T3 conservative combine failed: %.3e vs %.3e', ...
        U3.u2_theta_raw_mrad2, expected_u2_total));

% --- T4: u_rep > 0 ---
U4 = compute_uncertainty_raw(fres, cfg, 0.005, 0.003);
expected_u2_rep_x = 0.005^2;
assert(abs(U4.u2_rep_x_mrad2 - expected_u2_rep_x) < 1e-15, ...
    sprintf('T4 u2_rep_x=%.3e expected %.3e', U4.u2_rep_x_mrad2, expected_u2_rep_x));
assert(U4.u2_theta_x_raw_mrad2 > U.u2_theta_x_raw_mrad2, ...
    'T4 adding rep should increase u2_theta_x');

% --- T5: stage_residual > 0 ---
cfg5 = cfg;
cfg5.u_stage_residual_x_mrad = 0.01;
cfg5.u_stage_residual_y_mrad = 0.01;
U5 = compute_uncertainty_raw(fres, cfg5);
assert(abs(U5.u2_stage_x_mrad2 - 0.01^2) < 1e-15, ...
    sprintf('T5 u2_stage_x=%.3e expected %.3e', U5.u2_stage_x_mrad2, 0.01^2));
assert(U5.u2_theta_x_raw_mrad2 > U.u2_theta_x_raw_mrad2, ...
    'T5 adding stage should increase u2_theta_x');

% --- T6: budget_table 总和一致 ---
% U.budget_table 中 contrib_u2 总和 ≈ u2_theta_x + u2_theta_y
T = U5.budget_table;
sum_u2 = sum(T.contrib_mrad.^2);
expected_total = U5.u2_theta_x_raw_mrad2 + U5.u2_theta_y_raw_mrad2;
assert(abs(sum_u2 - expected_total) < 1e-12, ...
    sprintf('T6 budget sum=%.3e expected %.3e', sum_u2, expected_total));

% --- T7: U_raw_k2 < 1 mrad ---
assert(U.U_raw_k2_mrad < 1, ...
    sprintf('T7 U_raw_k2=%.3f too large', U.U_raw_k2_mrad));
assert(U5.U_raw_k2_mrad < 1, ...
    sprintf('T7 U5 U_raw_k2=%.3f too large', U5.U_raw_k2_mrad));

fprintf('test_compute_uncertainty: PASSED (7 sub-tests)\n');

end


function fres = make_mock_fres(mode_str, k_x, u_kx, k_y, u_ky)
fres = struct();
fres.test_mode_str    = mode_str;
fres.k_x_pix_per_mm   = k_x;
fres.k_y_pix_per_mm   = k_y;
fres.u_kx_pix_per_mm  = u_kx;
fres.u_ky_pix_per_mm  = u_ky;
fres.theta_x_raw_mrad = 0;
fres.theta_y_raw_mrad = 0;
fres.theta_raw_mrad   = 0;
fres.zone_id_str  = 'T3';
fres.feature_id   = 1;
fres.round_id     = 1;
fres.qc_pass      = true;
fres.qc_reason    = 'ok';
end
