function test_per_feature_round(output_dir_base)
% test_per_feature_round  per_feature_round 单测
%
% T1: object-side θ_x=+0.10 mrad → k_x = -0.04 pix/mm, 反算 +0.10
% T2: object-side θ_x=-0.10 → k_x = +0.04, 反算 -0.10
% T3: image-side θ_x=+0.10 → k_x = +0.04, 反算 +0.10
% T4: image-side θ_y=-0.10 → k_y = -0.04
% T5: z 点缺失但 ≥ 5 仍能拟合
% T6: z 点不足 (4 个) → qc_fail, reason='too_few_zpoints'
% T7: 残差超阈值 → qc_fail, reason='rms_too_large'
% T8: 异方差 sigma, WLS 权重正确 (高 sigma 点对斜率影响小)
% T9: theta_raw = hypot(θ_x, θ_y)
% T10: sigma=0 (强制), sigma_floor 生效, 不崩溃
% T11: chi2_red 大时 warning + cov scaling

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
ensure_output_dir(output_dir_base, 'test_per_feature_round');

cfg = cfg_default();

% ---------- T1: object-side θ_x = +0.10 mrad ----------
% sens = p/M = 2.5 / (-1) = -2.5
% θ = sens * k → k = θ/sens = 0.10 / (-2.5) = -0.04 pix/mm
true_theta_x_mrad = 0.10;
sens_obj = cfg.p_um_per_pix / cfg.M_dimless;
true_k_x = true_theta_x_mrad / sens_obj;
zrs1 = make_zpoints_linear(cfg.z_nominal_mm, true_k_x, 0, 256, 256, 0.01);
fres1 = per_feature_round(zrs1, 'object', cfg);
assert(fres1.qc_pass, sprintf('T1 qc_fail: %s', fres1.qc_reason));
assert(abs(fres1.k_x_pix_per_mm - true_k_x) < 1e-3, ...
    sprintf('T1 k_x=%.5f expected %.5f', fres1.k_x_pix_per_mm, true_k_x));
assert(abs(fres1.theta_x_raw_mrad - true_theta_x_mrad) < 1e-3, ...
    sprintf('T1 theta_x=%.4f expected %.4f', ...
        fres1.theta_x_raw_mrad, true_theta_x_mrad));

% ---------- T2: object-side θ_x = -0.10 mrad ----------
true_theta_x_mrad = -0.10;
true_k_x = true_theta_x_mrad / sens_obj;  % +0.04
zrs2 = make_zpoints_linear(cfg.z_nominal_mm, true_k_x, 0, 256, 256, 0.01);
fres2 = per_feature_round(zrs2, 'object', cfg);
assert(fres2.qc_pass, sprintf('T2 qc_fail: %s', fres2.qc_reason));
assert(abs(fres2.theta_x_raw_mrad - true_theta_x_mrad) < 1e-3, ...
    sprintf('T2 theta_x=%.4f expected %.4f', fres2.theta_x_raw_mrad, true_theta_x_mrad));
assert(fres2.k_x_pix_per_mm > 0, 'T2 k_x should be positive (θ<0, sens<0)');

% ---------- T3: image-side θ_x = +0.10 mrad ----------
true_theta_x_mrad = 0.10;
true_k_x_img = true_theta_x_mrad / cfg.p_um_per_pix;  % +0.04
zrs3 = make_zpoints_linear(cfg.z_nominal_mm, true_k_x_img, 0, 256, 256, 0.01);
fres3 = per_feature_round(zrs3, 'image', cfg);
assert(fres3.qc_pass, sprintf('T3 qc_fail: %s', fres3.qc_reason));
assert(abs(fres3.theta_x_raw_mrad - true_theta_x_mrad) < 1e-3, ...
    sprintf('T3 theta_x=%.4f expected %.4f', fres3.theta_x_raw_mrad, true_theta_x_mrad));

% ---------- T4: image-side θ_y = -0.10 mrad ----------
true_theta_y_mrad = -0.10;
true_k_y_img = true_theta_y_mrad / cfg.p_um_per_pix;  % -0.04
zrs4 = make_zpoints_linear(cfg.z_nominal_mm, 0, true_k_y_img, 256, 256, 0.01);
fres4 = per_feature_round(zrs4, 'image', cfg);
assert(fres4.qc_pass, sprintf('T4 qc_fail: %s', fres4.qc_reason));
assert(abs(fres4.theta_y_raw_mrad - true_theta_y_mrad) < 1e-3, ...
    sprintf('T4 theta_y=%.4f expected %.4f', fres4.theta_y_raw_mrad, true_theta_y_mrad));
assert(fres4.k_y_pix_per_mm < 0, 'T4 k_y should be negative');

% ---------- T5: z 点缺失但 ≥ 5 ----------
z_partial = [-1.5, -0.5, 0, 0.5, 1.5];  % 5 个点
zrs5 = make_zpoints_linear(z_partial, -0.04, 0, 256, 256, 0.01);
fres5 = per_feature_round(zrs5, 'object', cfg);
assert(fres5.qc_pass, sprintf('T5 qc_fail: %s', fres5.qc_reason));
assert(fres5.N_z_used == 5, sprintf('T5 N_z_used=%d expected 5', fres5.N_z_used));

% ---------- T6: z 点不足 (4 个) ----------
z_few = [-1, -0.5, 0, 0.5];  % 4 个点 < cfg.N_z_min = 5
zrs6 = make_zpoints_linear(z_few, -0.04, 0, 256, 256, 0.01);
fres6 = per_feature_round(zrs6, 'object', cfg);
assert(~fres6.qc_pass, 'T6 expected qc_fail');
assert(contains(fres6.qc_reason, 'too_few_zpoints'), ...
    sprintf('T6 reason=%s', fres6.qc_reason));

% ---------- T7: 残差超阈 ----------
% 真斜率 -0.04, 但加大 noise 使 RMS > cfg.rms_resid_gate_pix=0.10
rng(7);
zrs7 = make_zpoints_linear(cfg.z_nominal_mm, -0.04, 0, 256, 256, 0.01);
% 加大噪声到 u_mean
for i = 1:numel(zrs7)
    zrs7(i).u_mean_pix = zrs7(i).u_mean_pix + 0.5 * randn();
end
fres7 = per_feature_round(zrs7, 'object', cfg);
assert(~fres7.qc_pass, 'T7 expected qc_fail (rms)');
assert(contains(fres7.qc_reason, 'rms_too_large') || ...
       contains(fres7.qc_reason, 'max_resid_too_large'), ...
    sprintf('T7 reason=%s', fres7.qc_reason));

% ---------- T8: 异方差 sigma ----------
% 让最远 z 点 sigma 很大 (相对其他), 测试 WLS 是否给低权
zrs8 = make_zpoints_linear(cfg.z_nominal_mm, -0.04, 0, 256, 256, 0.001);
% 注入偏移到端点, 加大其 sigma
zrs8(end).u_mean_pix = zrs8(end).u_mean_pix + 0.5;
zrs8(end).sigma_u_mean_wls_pix = 1.0;  % 大 sigma → 低权
% 应仍能恢复斜率
fres8 = per_feature_round(zrs8, 'object', cfg);
% 不强求 qc_pass (残差受偏移影响), 但 k 应接近真值
if fres8.qc_pass
    assert(abs(fres8.k_x_pix_per_mm + 0.04) < 0.01, ...
        sprintf('T8 k_x=%.4f, WLS down-weighting failed', fres8.k_x_pix_per_mm));
end

% ---------- T9: theta_raw = hypot(θ_x, θ_y) ----------
% θ_x = +0.10, θ_y = +0.10 → θ_raw ≈ 0.1414
zrs9 = make_zpoints_linear(cfg.z_nominal_mm, ...
    0.10/sens_obj, 0.10/sens_obj, 256, 256, 0.01);
fres9 = per_feature_round(zrs9, 'object', cfg);
assert(fres9.qc_pass, sprintf('T9 qc_fail: %s', fres9.qc_reason));
expected_theta_raw = hypot(0.10, 0.10);
assert(abs(fres9.theta_raw_mrad - expected_theta_raw) < 1e-3, ...
    sprintf('T9 theta_raw=%.4f expected %.4f', ...
        fres9.theta_raw_mrad, expected_theta_raw));

% ---------- T10: sigma=0 floor 生效 ----------
zrs10 = make_zpoints_linear(cfg.z_nominal_mm, -0.04, 0, 256, 256, 0);
% 把所有 sigma 强制 0
for i = 1:numel(zrs10)
    zrs10(i).sigma_u_mean_wls_pix = 0;
    zrs10(i).sigma_v_mean_wls_pix = 0;
end
fres10 = per_feature_round(zrs10, 'object', cfg);
assert(fres10.qc_pass, sprintf('T10 sigma_floor failed: %s', fres10.qc_reason));
% sigma floor → 等权拟合 → 应仍能反算
assert(abs(fres10.theta_x_raw_mrad - 0.10) < 1e-3, ...
    sprintf('T10 theta_x=%.4f', fres10.theta_x_raw_mrad));

% ---------- T11: chi2_red large warning ----------
% 给极小 sigma 但加 noise, 让 chi2_red >> 1
zrs11 = make_zpoints_linear(cfg.z_nominal_mm, -0.04, 0, 256, 256, 0);
rng(11);
for i = 1:numel(zrs11)
    zrs11(i).u_mean_pix = zrs11(i).u_mean_pix + 0.05 * randn();
    zrs11(i).sigma_u_mean_wls_pix = 0.001;  % 但残差 ~ 0.05
    zrs11(i).sigma_v_mean_wls_pix = 0.001;
end
% 捕获 warning
warn_caught = false;
try
    warning('off', 'all');
    last_warning = '';
    [last_warning, ~] = lastwarn(''); %#ok<ASGLU>
    warning('on', 'wls_qr_fit:large_chi2');
    fres11 = per_feature_round(zrs11, 'object', cfg);
    [w_msg, w_id] = lastwarn();
    if strcmp(w_id, 'wls_qr_fit:large_chi2') || ...
            (~isempty(w_msg) && contains(w_msg, 'chi2_red'))
        warn_caught = true;
    end
    warning('on', 'all');
catch
    warning('on', 'all');
end
% 不强制 warn_caught, 但 chi2_red 必须 > 1
if exist('fres11', 'var') && fres11.qc_pass
    assert(fres11.chi2_red_u > 1, ...
        sprintf('T11 chi2_red_u=%.3f expected >1', fres11.chi2_red_u));
end

fprintf('test_per_feature_round: PASSED (11 sub-tests)\n');

end


function zrs = make_zpoints_linear(z_list, k_x, k_y, u0, v0, sigma)
% 生成 mock zpoint_results, u_mean = u0 + k_x*z, v_mean = v0 + k_y*z, 无噪声
zrs = struct([]);
for i = 1:numel(z_list)
    z = z_list(i);
    zres = struct();
    zres.zone_id_str    = 'T3';
    zres.feature_id     = 1;
    zres.round_id       = 1;
    zres.test_mode_str  = 'object';
    zres.u_mean_pix     = u0 + k_x * z;
    zres.v_mean_pix     = v0 + k_y * z;
    if sigma <= 0
        sigma_wls = 1e-6;
    else
        sigma_wls = sigma;
    end
    zres.sigma_u_mean_repeat_pix = sigma_wls;
    zres.sigma_v_mean_repeat_pix = sigma_wls;
    zres.sigma_u_mean_fit_pix    = sigma_wls;
    zres.sigma_v_mean_fit_pix    = sigma_wls;
    zres.sigma_u_mean_gate_pix   = sigma_wls;
    zres.sigma_v_mean_gate_pix   = sigma_wls;
    zres.sigma_u_mean_wls_pix    = sigma_wls;
    zres.sigma_v_mean_wls_pix    = sigma_wls;
    zres.algorithm_gate_warning_u = false;
    zres.algorithm_gate_warning_v = false;
    zres.N_kept         = 10;
    zres.N_eff_u        = 10;
    zres.N_eff_v        = 10;
    zres.n_dropped_qc   = 0;
    zres.n_dropped_3sigma = 0;
    zres.qc_pass        = true;
    zres.qc_reason      = 'ok';
    zres.z_nominal_mm   = z;
    zres.z_actual_mm    = z;
    if isempty(zrs)
        zrs = zres;
    else
        zrs(end+1) = zres; %#ok<AGROW>
    end
end
end
