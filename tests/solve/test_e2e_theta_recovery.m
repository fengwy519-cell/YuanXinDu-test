function test_e2e_theta_recovery(output_dir_base)
% test_e2e_theta_recovery — 端到端 θ-恢复 (链路级, 合成质心 → 反算 θ±U → 护带判定)
%
% 守护什么: 交付物"整条解算链给对答案"。注入已知斜率(= 已知 θ), 喂**真实**
%   per_zpoint → per_feature_round → compute_uncertainty_raw, 断言:
%   (T1) 反算 θ 落在注入值附近; (T2) U 有限为正 + 护带判定 PASS; (T3) 超标 θ 判 FAIL。
% 为何这样写: 不经图像仿真/优化器 → 秒级、确定性、Octave 可跑; 取代随 A2 脚手架
%   删除的 test_end_to_end_C0/C1/C4 的"恢复正确性"保证。图像级 smoke 见
%   tests/_legacy/test_run_pattern_telecentricity 与 demos/run_end_to_end_demo。

if nargin < 1, output_dir_base = 'output/test_artifacts'; end %#ok<NASGU>
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = fileparts(fileparts(pwd));
else, proj_root = fileparts(fileparts(fileparts(this_file))); end
addpath(genpath(fullfile(proj_root, 'solve')));

cfg  = cfg_default();
mode = 'object';
sens = cfg.p_um_per_pix / cfg.M_dimless;        % object-side 灵敏度 (= -2.5)

% ---------- T1: 注入已知斜率 → 恢复 θ ----------
rng(20260601);
z_list  = cfg.z_nominal_mm(:);
theta_x_true = 0.10; theta_y_true = 0.00;       % mrad
k_x = theta_x_true / sens; k_y = theta_y_true / sens;   % pix/mm
u0 = 256.5; v0 = 257.5; sigma_pix = 0.01; N = 10;

zres_arr = build_zres(z_list, u0, v0, k_x, k_y, sigma_pix, N, cfg);
fres = per_feature_round(zres_arr, mode, cfg);
assert(fres.qc_pass, sprintf('T1 per_feature_round qc fail: %s', fres.qc_reason));
assert(abs(fres.theta_x_raw_mrad - theta_x_true) < 0.02, ...
    sprintf('T1 θ_x 恢复 %.4f, 注入 %.4f (差 > 0.02 mrad)', fres.theta_x_raw_mrad, theta_x_true));
assert(abs(fres.theta_y_raw_mrad - theta_y_true) < 0.02, ...
    sprintf('T1 θ_y 恢复 %.4f, 注入 %.4f', fres.theta_y_raw_mrad, theta_y_true));

% ---------- T2: U 合理 + 护带判定 (combine 的判据, 不调 datetime-依赖的 combine) ----------
U = compute_uncertainty_raw(fres, cfg);
assert(isfinite(U.U_raw_k2_mrad) && U.U_raw_k2_mrad > 0, 'T2 U_k2 非正/非有限');
theta_mag = hypot(fres.theta_x_raw_mrad, fres.theta_y_raw_mrad);
assert((theta_mag + U.U_raw_k2_mrad) <= cfg.theta_spec_mrad, ...
    sprintf('T2 θ(%.4f)+U(%.4f) 应 ≤ spec(%.2f) → PASS', theta_mag, U.U_raw_k2_mrad, cfg.theta_spec_mrad));

% ---------- T3: 注入超标 θ_x=0.30 → 护带判定应 FAIL ----------
k_big = 0.30 / sens;
zres_big = build_zres(z_list, u0, v0, k_big, 0, sigma_pix, N, cfg);
fres_big = per_feature_round(zres_big, mode, cfg);
U_big = compute_uncertainty_raw(fres_big, cfg);
theta_big = hypot(fres_big.theta_x_raw_mrad, fres_big.theta_y_raw_mrad);
assert((theta_big + U_big.U_raw_k2_mrad) > cfg.theta_spec_mrad, ...
    sprintf('T3 超标 θ(%.4f) 应判 FAIL', theta_big));

fprintf('[PASS] test_e2e_theta_recovery: 注入 θ_x=0.10 → 恢复 %.4f, U_k2=%.4f; 超标 0.30 → FAIL ✓\n', ...
    fres.theta_x_raw_mrad, U.U_raw_k2_mrad);
end


% ================= helpers =================
function zres_arr = build_zres(z_list, u0, v0, k_x, k_y, sigma_pix, N, cfg)
% 每个 z 造 N 帧 (质心 = 线性 in z + 高斯噪声), 走真实 per_zpoint 聚合。
zres_arr = struct([]);
for iz = 1:numel(z_list)
    z = z_list(iz);
    frs = repmat(mk_frame(), N, 1);
    for f = 1:N
        frs(f) = mk_frame(u0 + k_x * z + sigma_pix * randn(), ...
                          v0 + k_y * z + sigma_pix * randn(), sigma_pix);
    end
    zr = per_zpoint(frs, cfg);
    zr.z_nominal_mm = z; zr.z_actual_mm = z;
    if isempty(zres_arr), zres_arr = zr; else, zres_arr(end + 1) = zr; end %#ok<AGROW>
end
end

function fr = mk_frame(u, v, s)
if nargin == 0, u = NaN; v = NaN; s = NaN; end
fr = struct('u_c_pix', u, 'v_c_pix', v, ...
    'sigma_center_u_pix', s, 'sigma_center_v_pix', s, ...
    'qc_pass', true, 'qc_reason', 'ok', ...
    'zone_id_str', 'F00_TEST', 'feature_id', 2, 'round_id', 1, 'test_mode_str', 'object');
end
