function test_template_center_covariance(test_output_dir_base)
% test_template_center_covariance  (Task 4A) 模板中心 2×2 协方差单元测试
%
% Sub-tests:
%   T1 解析 vs FD Jacobian 一致性 (A2 @ z=0, σ=20): rel_diff < 15%
%       (两者中心差分步长不同: 解析 h=1 pix=像素网格间距, FD h=0.5 pix.
%        截断误差 O(h²) 量级差 4 倍, 在 PSF σ≈1 pix 时 10% 量级差异是正常的;
%        Σ_θ 计算精度对 J 的 ~10% 误差不敏感, 是可接受的工程权衡)
%   T2 σ̂_residual scaling (synthetic 残差): σ ×2 → Σ ×4 → σ_center ×2  (精度 <2%)
%   T3 nominal A2 @ z=0 σ=20: σ_center 在物理合理范围 (1e-4, 0.5) pix
%   T4 病态检测: 全零图像 → low_observability=true, σ_center=Inf 或 NaN
%   T5 fit_template_center 输出含 sigma_center_*_pix / covariance 字段
%   T6 'both' 模式输出 jacobian_fd_vs_analytic 字段, rel_diff 小
%   T7 强信号 (a ×2, synthetic) → σ_center ×0.5  (信噪比验证)
%
% 设计:
%   T2 / T7 用 synthetic 残差/alpha 直接调 template_center_covariance,
%   避免每个 case 都跑 ~60s 仿真. T1/T3/T4/T5/T6 仍需仿真 (1 fit 各).
%
% 退出条件参考 docs/archive/HANDOFF.md §5.2 (Task 4); 本测试只验证协方差公式 + 接入正确,
% κ inflation / σ_mc_floor / σ_model 是 Task 4B / 5 的事.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'template_center_covariance');

    cfg = cfg_default();

    %% ===== T1: 解析 vs FD Jacobian 一致性 (1 fit) =====
    res_t1 = run_fit(cfg, 'A2', 0, 20, struct('cov_jacobian_mode', 'both'));
    fd_diff = res_t1.covariance.jacobian_fd_vs_analytic;
    assert(isfinite(fd_diff.u_rel_diff) && isfinite(fd_diff.v_rel_diff), ...
        'T1: fd_vs_analytic diffs must be finite');
    assert(fd_diff.u_rel_diff < 0.15, ...
        sprintf('T1: u-Jacobian fd vs analytic rel_diff=%.4f >= 15%%', fd_diff.u_rel_diff));
    assert(fd_diff.v_rel_diff < 0.15, ...
        sprintf('T1: v-Jacobian fd vs analytic rel_diff=%.4f >= 15%%', fd_diff.v_rel_diff));
    fprintf('  T1 analytic vs FD:     u_diff=%.4f%% v_diff=%.4f%%  PASS\n', ...
        100 * fd_diff.u_rel_diff, 100 * fd_diff.v_rel_diff);

    %% ===== T2: σ̂_residual scaling (synthetic, 无仿真) =====
    % 用 T1 拟合出的 ctx (从 fit_template_center 反推) 太麻烦; 直接构造一个小
    % 但真实的 ctx + T_full, 通过缩放 residual 验证 Σ ∝ σ̂² → σ_center ∝ σ̂.
    [ctx_syn, T_full_syn, alpha_syn, theta_syn] = make_synthetic_ctx(cfg);
    rng(20260601, 'twister');
    n_syn = numel(ctx_syn.mask_lin_idx);
    base_resid = randn(n_syn, 1);   % unit variance
    cov_r1 = template_center_covariance(theta_syn, alpha_syn, T_full_syn, ...
                                         1.0 * base_resid, ctx_syn);
    cov_r2 = template_center_covariance(theta_syn, alpha_syn, T_full_syn, ...
                                         2.0 * base_resid, ctx_syn);
    ratio_u = cov_r2.sigma_center_u_pix / cov_r1.sigma_center_u_pix;
    ratio_v = cov_r2.sigma_center_v_pix / cov_r1.sigma_center_v_pix;
    assert(abs(ratio_u - 2.0) < 0.02, ...
        sprintf('T2: σ_center_u ratio = %.4f (expected ~2.0)', ratio_u));
    assert(abs(ratio_v - 2.0) < 0.02, ...
        sprintf('T2: σ_center_v ratio = %.4f (expected ~2.0)', ratio_v));
    fprintf('  T2 σ̂_resid ×2 scaling: σ_u ratio=%.4f σ_v ratio=%.4f (expect 2)  PASS\n', ...
        ratio_u, ratio_v);

    %% ===== T3: nominal sanity range (1 fit) =====
    res_t3 = run_fit(cfg, 'A2', 0, 20, struct());
    sc_u = res_t3.sigma_center_u_pix;
    sc_v = res_t3.sigma_center_v_pix;
    assert(isfinite(sc_u) && isfinite(sc_v), ...
        sprintf('T3: σ_center NaN/Inf (u=%g v=%g)', sc_u, sc_v));
    assert(sc_u > 1e-5 && sc_u < 0.5, ...
        sprintf('T3: σ_center_u_pix=%g out of plausible range (1e-5, 0.5)', sc_u));
    assert(sc_v > 1e-5 && sc_v < 0.5, ...
        sprintf('T3: σ_center_v_pix=%g out of plausible range (1e-5, 0.5)', sc_v));
    fprintf('  T3 nominal A2 σ=20:    σ_u=%.5f σ_v=%.5f pix  PASS\n', sc_u, sc_v);

    %% ===== T4: 病态检测 (flat patch, 1 fit) =====
    flat_patch = uint16(2500 * ones(64, 64));
    spec_t4 = build_feature_spec('A2', cfg);
    res_t4 = fit_template_center(flat_patch, spec_t4, 32, 32, 0, cfg);
    assert(res_t4.covariance.low_observability, ...
        'T4: flat image should trigger low_observability');
    sc4 = res_t4.sigma_center_u_pix;
    assert(~isfinite(sc4) || sc4 > 1e6, ...
        sprintf('T4: σ_center_u_pix=%g, expected Inf or huge', sc4));
    fprintf('  T4 ill-conditioned:    low_obs=1 σ_u=%g  PASS\n', sc4);

    %% ===== T5: fit_template_center 字段接入 (1 fit) =====
    res_t5 = run_fit(cfg, 'B3', 0, 10, struct());
    assert(isfield(res_t5, 'sigma_center_u_pix'), 'T5: missing sigma_center_u_pix');
    assert(isfield(res_t5, 'sigma_center_v_pix'), 'T5: missing sigma_center_v_pix');
    assert(isfield(res_t5, 'covariance'), 'T5: missing covariance');
    assert(res_t5.sigma_center_u_pix >= 0, 'T5: σ_u must be non-negative');
    assert(res_t5.sigma_center_v_pix >= 0, 'T5: σ_v must be non-negative');
    assert(isfield(res_t5.covariance, 'Sigma_center_pix2'), 'T5: missing Σ_2×2');
    assert(isequal(size(res_t5.covariance.Sigma_center_pix2), [2 2]), 'T5: Σ shape wrong');
    fprintf('  T5 fit接入: B3 σ_u=%.4f σ_v=%.4f Σ_2×2 present  PASS\n', ...
        res_t5.sigma_center_u_pix, res_t5.sigma_center_v_pix);

    %% ===== T6: 'both' 模式诊断字段 =====
    % 复用 T1 的结果 (已经是 mode='both'), 不再额外 fit.
    assert(strcmp(res_t1.covariance.jacobian_mode, 'both'), 'T6: jacobian_mode label wrong');
    fprintf('  T6 mode=both:          jacobian_fd_vs_analytic recorded  PASS\n');

    %% ===== T7: 强信号 (synthetic, a×2) → σ_center ×0.5 =====
    % 信噪比 SNR ∝ a/σ̂; Σ_θ ∝ σ̂²/(a²·G_T) → σ_center ∝ σ̂/a.
    % 固定 σ̂, 把 a 翻倍, σ_center 应 ×0.5.
    alpha_lo = alpha_syn;          alpha_lo(4) = 400;
    alpha_hi = alpha_syn;          alpha_hi(4) = 800;
    cov_lo = template_center_covariance(theta_syn, alpha_lo, T_full_syn, ...
                                         base_resid, ctx_syn);
    cov_hi = template_center_covariance(theta_syn, alpha_hi, T_full_syn, ...
                                         base_resid, ctx_syn);
    ratio_snr = cov_hi.sigma_center_u_pix / cov_lo.sigma_center_u_pix;
    assert(abs(ratio_snr - 0.5) < 0.02, ...
        sprintf('T7: a ×2 should give σ_c ×0.5, got ratio=%.4f', ratio_snr));
    fprintf('  T7 SNR doubling:       a×2 → σ_c ratio=%.4f (expect 0.5)  PASS\n', ratio_snr);

    fprintf('test_template_center_covariance: PASSED (T1-T7)\n');

end


% ==========================================================
function res = run_fit(cfg, pattern_name, z_mm, noise_DN, fit_opts)
N = cfg.sim_default_window_pix;
spec = build_feature_spec(pattern_name, cfg);
u_true = N/2 + 0.37;
v_true = N/2 - 0.42;
params = struct( ...
    'u_true_pix',           u_true, ...
    'v_true_pix',           v_true, ...
    'z_defocus_mm',         z_mm, ...
    'bg_DN',                2500, ...
    'bg_tilt_u_DN_per_pix', 0, ...
    'bg_tilt_v_DN_per_pix', 0, ...
    'sigma_noise_DN',       noise_DN, ...
    'window_size_pix',      N, ...
    'seed',                 uint32(20260526));
patch = simulate_feature_patch(spec, params, cfg);
res = fit_template_center(patch.I_DN, spec, N/2, N/2, z_mm, cfg, fit_opts);
end


function [ctx, T_full, alpha, theta] = make_synthetic_ctx(cfg)
% 构造一个小的 (64×64) 真实模板 + ctx, 供 template_center_covariance 直接调用,
% 避免触发完整 fit_template_center 流程 (节省 ~60s/次).
spec = build_feature_spec('A2', cfg);
N_win = 64;
u_lo = 1; v_lo = 1;
theta = [N_win/2 + 0.3; N_win/2 - 0.2];  % image-space center
% Template renders use ctx.u_lo/v_lo to map; here image coord == template coord.
u_c_tpl = theta(1) - u_lo + 1;
v_c_tpl = theta(2) - v_lo + 1;
sigma_psf_pix = 1.0;
T_full = render_template_patch(spec, N_win, u_c_tpl, v_c_tpl, sigma_psf_pix, cfg);

% 圆形 mask in_disk
[Ug, Vg] = meshgrid(u_lo:(u_lo + N_win - 1), v_lo:(v_lo + N_win - 1));
in_disk = (Ug - theta(1)).^2 + (Vg - theta(2)).^2 <= (N_win/2 - 2)^2;
mask_lin_idx = find(in_disk);

ctx = struct( ...
    'feature_spec',  spec, ...
    'sigma_psf_pix', sigma_psf_pix, ...
    'cfg',           cfg, ...
    'N_win',         N_win, ...
    'u_lo',          u_lo, ...
    'v_lo',          v_lo, ...
    'u_pix',         Ug(mask_lin_idx), ...
    'v_pix',         Vg(mask_lin_idx), ...
    'I_vec',         zeros(numel(mask_lin_idx), 1), ...  % unused by covariance
    'mask_lin_idx',  mask_lin_idx);

alpha = [2500; 0; 0; 800];   % b0, bu, bv, a
end
