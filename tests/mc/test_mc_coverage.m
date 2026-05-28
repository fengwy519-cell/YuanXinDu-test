function test_mc_coverage(test_output_dir_base)
% test_mc_coverage  (Task 5B) compute_mc_coverage 单元测试
%
% 用合成 records (已知分布) 验公式而非依赖真实 fit, 跑得快 (<5s on Octave).
%
% 测试范围 (10 sub-test):
%   T1  schema:           输出 struct array 字段集合 + 顺序固定
%   T2  零误差:           e=0 → coverage=1, kappa=1, bias=0, rmse=0
%   T3  std-1 高斯:       e ~ N(0, σ_used) → coverage_1σ ≈ 0.683, κ ≈ 1
%   T4  std-2 高斯:       e ~ N(0, 2σ_used) → coverage_1σ ≈ 0.38, κ ≈ 2
%   T5  bias:             e ~ N(μ, σ) → bias_u ≈ μ 检测
%   T6  按 (pattern, z) 切片: 多 cell 输入 → 分组正确
%   T7  insufficient:     n_seeds < min → NaN + insufficient_samples=true
%   T8  低 obs 过滤:      low_observability=true 默认丢弃
%   T9  Mahalanobis 2D:   各向同性 σ=1 高斯 → coverage_95_ellipse ≈ 0.95
%   T10 error_rate:       success=false 丢弃 → 计入 dropped_error
%
% 不依赖 simulate_feature_patch / fit_template_center — 全部 records 手工合成.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'mc_coverage');

    rng_seed = 20260527;

    %% ===== T1: schema =====
    recs = make_synth_records('A2', 0, 100, 0.05, 0.05, 0, rng_seed);
    cov = compute_mc_coverage(recs);
    assert(numel(cov) == 1, 'T1: expect 1 cell, got %d', numel(cov));
    expected_fields = { ...
        'pattern','z_mm','n_seeds_input','n_seeds_used', ...
        'n_seeds_dropped_error','n_seeds_dropped_low_obs','insufficient_samples', ...
        'bias_u_pix','bias_v_pix','std_u_pix','std_v_pix', ...
        'rmse_u_pix','rmse_v_pix', ...
        'mean_sigma_used_u_pix','mean_sigma_used_v_pix', ...
        'coverage_1sigma_u','coverage_1sigma_v', ...
        'coverage_2sigma_u','coverage_2sigma_v', ...
        'kappa_u','kappa_v', ...
        'mahal_method','coverage_95_ellipse', ...
        'low_obs_rate','error_rate'};
    assert(isequal(sort(fieldnames(cov)), sort(expected_fields(:))), ...
        'T1: field set mismatch');
    fprintf('  T1 schema:            %d fields  PASS\n', numel(fieldnames(cov)));

    %% ===== T2: 零误差 =====
    recs = make_synth_records('A2', 0, 100, 0.05, 0.05, 0, rng_seed);
    % 覆写 e=0
    for k = 1:numel(recs)
        recs(k).e_u_pix = 0;
        recs(k).e_v_pix = 0;
    end
    cov = compute_mc_coverage(recs);
    assert(cov.bias_u_pix == 0 && cov.bias_v_pix == 0, ...
        'T2: bias should be exactly 0');
    assert(cov.rmse_u_pix == 0 && cov.rmse_v_pix == 0, 'T2: rmse should be 0');
    assert(cov.coverage_1sigma_u == 1 && cov.coverage_1sigma_v == 1, ...
        'T2: coverage_1σ should be 1.0');
    assert(cov.kappa_u == 1 && cov.kappa_v == 1, ...
        'T2: kappa should be max(1, 0) = 1');
    fprintf('  T2 zero error:        bias=0 cov=1 κ=1  PASS\n');

    %% ===== T3: std-1 高斯 =====
    % e ~ N(0, σ_used), σ_used=0.05; 1σ coverage 应 ≈ 0.683
    rng(rng_seed, 'twister');
    recs = make_synth_records('A2', 0, 5000, 0.05, 0.05, 0, rng_seed);
    sigma = 0.05;
    for k = 1:numel(recs)
        recs(k).e_u_pix = sigma * randn();
        recs(k).e_v_pix = sigma * randn();
    end
    cov = compute_mc_coverage(recs);
    assert(abs(cov.coverage_1sigma_u - 0.683) < 0.03, ...
        'T3: coverage_1σ_u=%.4f far from 0.683', cov.coverage_1sigma_u);
    assert(abs(cov.coverage_1sigma_v - 0.683) < 0.03, ...
        'T3: coverage_1σ_v=%.4f far from 0.683', cov.coverage_1sigma_v);
    assert(abs(cov.coverage_2sigma_u - 0.954) < 0.02, ...
        'T3: coverage_2σ_u=%.4f far from 0.954', cov.coverage_2sigma_u);
    assert(abs(cov.kappa_u - 1) < 0.07, ...
        'T3: kappa_u=%.4f far from 1', cov.kappa_u);
    fprintf('  T3 N(0,σ):            cov1σ=(%.3f,%.3f) cov2σ=(%.3f,%.3f) κ=(%.3f,%.3f)  PASS\n', ...
        cov.coverage_1sigma_u, cov.coverage_1sigma_v, ...
        cov.coverage_2sigma_u, cov.coverage_2sigma_v, ...
        cov.kappa_u, cov.kappa_v);

    %% ===== T4: std-2 高斯 (sigma_used 低估 2 倍) =====
    % 真实 e ~ N(0, 2σ), 报告 σ_used = σ → r = e/σ ~ N(0, 2);
    % P(|r| < 1) ≈ 2 Φ(0.5) - 1 ≈ 0.383; κ ≈ 2.
    rng(rng_seed + 1, 'twister');
    recs = make_synth_records('A2', 0, 5000, 0.05, 0.05, 0, rng_seed);
    sigma_true = 0.10;     % 真实
    sigma_used = 0.05;     % 报告
    for k = 1:numel(recs)
        recs(k).e_u_pix = sigma_true * randn();
        recs(k).e_v_pix = sigma_true * randn();
        recs(k).sigma_used_u_pix = sigma_used;
        recs(k).sigma_used_v_pix = sigma_used;
    end
    cov = compute_mc_coverage(recs);
    assert(abs(cov.coverage_1sigma_u - 0.383) < 0.03, ...
        'T4: coverage_1σ_u=%.4f far from 0.383', cov.coverage_1sigma_u);
    assert(abs(cov.kappa_u - 2) < 0.10, ...
        'T4: kappa_u=%.4f far from 2', cov.kappa_u);
    fprintf('  T4 σ_used 低估 2×:    cov1σ=%.3f (expect ~0.38) κ=%.3f (expect ~2)  PASS\n', ...
        cov.coverage_1sigma_u, cov.kappa_u);

    %% ===== T5: bias =====
    rng(rng_seed + 2, 'twister');
    recs = make_synth_records('A2', 0, 2000, 0.05, 0.05, 0, rng_seed);
    mu_u = 0.02;
    mu_v = -0.03;
    sigma = 0.05;
    for k = 1:numel(recs)
        recs(k).e_u_pix = mu_u + sigma * randn();
        recs(k).e_v_pix = mu_v + sigma * randn();
    end
    cov = compute_mc_coverage(recs);
    assert(abs(cov.bias_u_pix - mu_u) < 0.005, ...
        'T5: bias_u=%.4f expected %.4f', cov.bias_u_pix, mu_u);
    assert(abs(cov.bias_v_pix - mu_v) < 0.005, ...
        'T5: bias_v=%.4f expected %.4f', cov.bias_v_pix, mu_v);
    fprintf('  T5 bias:              bias=(%.4f,%.4f) (truth=(%.4f,%.4f))  PASS\n', ...
        cov.bias_u_pix, cov.bias_v_pix, mu_u, mu_v);

    %% ===== T6: (pattern, z) 切片 =====
    rng(rng_seed + 3, 'twister');
    r1 = make_synth_records('A2', 0,    50, 0.05, 0.05, 0, rng_seed);
    r2 = make_synth_records('A2', 0.5,  50, 0.08, 0.08, 0, rng_seed);
    r3 = make_synth_records('A4', 0,    50, 0.03, 0.03, 0, rng_seed);
    recs = [r1; r2; r3];
    for k = 1:numel(recs)
        recs(k).e_u_pix = 0.01 * randn();
        recs(k).e_v_pix = 0.01 * randn();
    end
    cov = compute_mc_coverage(recs);
    assert(numel(cov) == 3, 'T6: expect 3 cells, got %d', numel(cov));
    cell_keys = arrayfun(@(c) sprintf('%s|%.2f', c.pattern, c.z_mm), cov, ...
        'UniformOutput', false);
    assert(any(strcmp(cell_keys, 'A2|0.00')), 'T6: missing A2|0');
    assert(any(strcmp(cell_keys, 'A2|0.50')), 'T6: missing A2|0.5');
    assert(any(strcmp(cell_keys, 'A4|0.00')), 'T6: missing A4|0');
    fprintf('  T6 (pattern, z) split: %d cells  PASS\n', numel(cov));

    %% ===== T7: insufficient samples =====
    recs = make_synth_records('A2', 0, 3, 0.05, 0.05, 0, rng_seed);
    for k = 1:numel(recs), recs(k).e_u_pix = 0.01; recs(k).e_v_pix = 0.01; end
    cov = compute_mc_coverage(recs);   % default min_n_seeds = 5
    assert(cov.insufficient_samples, 'T7: should mark insufficient');
    assert(isnan(cov.bias_u_pix), 'T7: stats should be NaN');
    fprintf('  T7 insufficient:      n=3 < 5 → NaN + flag  PASS\n');

    %% ===== T8: low_obs 默认丢弃 =====
    rng(rng_seed + 4, 'twister');
    recs = make_synth_records('A2', 0, 100, 0.05, 0.05, 0, rng_seed);
    for k = 1:numel(recs)
        recs(k).e_u_pix = 0.05 * randn();
        recs(k).e_v_pix = 0.05 * randn();
    end
    % 标 20 个 low_obs
    for k = 1:20
        recs(k).low_observability = true;
    end
    cov_excl = compute_mc_coverage(recs);     % include_low_obs = false (默认)
    cov_incl = compute_mc_coverage(recs, struct('include_low_obs', true));
    assert(cov_excl.n_seeds_used == 80, ...
        'T8: excluded n_used=%d expected 80', cov_excl.n_seeds_used);
    assert(cov_incl.n_seeds_used == 100, ...
        'T8: included n_used=%d expected 100', cov_incl.n_seeds_used);
    assert(abs(cov_excl.low_obs_rate - 0.20) < 1e-6, ...
        'T8: low_obs_rate=%.4f expected 0.20', cov_excl.low_obs_rate);
    fprintf('  T8 low_obs filter:    excl→%d incl→%d rate=%.2f  PASS\n', ...
        cov_excl.n_seeds_used, cov_incl.n_seeds_used, cov_excl.low_obs_rate);

    %% ===== T9: Mahalanobis 2D =====
    % 各向同性 e ~ N(0, I) (σ_u = σ_v = 1, 互独立); sample cov ≈ I;
    % d² = e_u² + e_v² ~ χ²_2 → P(d² < 5.991) ≈ 0.95
    rng(rng_seed + 5, 'twister');
    recs = make_synth_records('A2', 0, 5000, 1, 1, 0, rng_seed);
    for k = 1:numel(recs)
        recs(k).e_u_pix = randn();
        recs(k).e_v_pix = randn();
    end
    cov = compute_mc_coverage(recs);
    assert(strcmp(cov.mahal_method, 'sample_cov'), ...
        'T9: mahal_method=%s expected sample_cov', cov.mahal_method);
    assert(abs(cov.coverage_95_ellipse - 0.95) < 0.02, ...
        'T9: coverage_95=%.4f far from 0.95', cov.coverage_95_ellipse);
    fprintf('  T9 Mahalanobis 95%%:   cov95=%.3f (expect ~0.95)  PASS\n', ...
        cov.coverage_95_ellipse);

    %% ===== T10: error_rate =====
    recs = make_synth_records('A2', 0, 100, 0.05, 0.05, 0, rng_seed);
    for k = 1:numel(recs)
        recs(k).e_u_pix = 0.01;
        recs(k).e_v_pix = 0.01;
    end
    % 标 15 个 error (success=false)
    for k = 1:15
        recs(k).success  = false;
        recs(k).error_id = 'TestError:fake';
    end
    cov = compute_mc_coverage(recs);
    assert(cov.n_seeds_dropped_error == 15, ...
        'T10: dropped_error=%d expected 15', cov.n_seeds_dropped_error);
    assert(cov.n_seeds_used == 85, ...
        'T10: n_used=%d expected 85', cov.n_seeds_used);
    assert(abs(cov.error_rate - 0.15) < 1e-6, 'T10: error_rate=%.4f', cov.error_rate);
    fprintf('  T10 error filter:     dropped=%d used=%d rate=%.2f  PASS\n', ...
        cov.n_seeds_dropped_error, cov.n_seeds_used, cov.error_rate);

    fprintf('test_mc_coverage: PASSED (T1-T10)\n');

end


% =========================================================================
function recs = make_synth_records(pattern, z_mm, n, sigma_used_u, sigma_used_v, ...
                                    seed_base, rng_seed) %#ok<INUSD>
% 造 n 条合成 record, 字段集合 = make_mc_record_template, e_u/v 默认 0,
% 调用方覆写 e_u_pix/e_v_pix/sigma_used/success/low_obs 等字段做不同测试.
tmpl_job = struct( ...
    'job_idx', uint32(1), 'pattern', pattern, 'z_mm', z_mm, ...
    'sigma_noise_DN', 0, 'phase_u_pix', 0.5, 'phase_v_pix', 0.5, ...
    'seed', uint32(seed_base + 1));
tmpl = make_mc_record_template(tmpl_job);
recs = repmat(tmpl, n, 1);
for k = 1:n
    recs(k).job_idx          = uint32(k);
    recs(k).seed             = uint32(seed_base + k);
    recs(k).u_true_pix       = 32.5;
    recs(k).v_true_pix       = 32.5;
    recs(k).u_fit_pix        = 32.5;
    recs(k).v_fit_pix        = 32.5;
    recs(k).e_u_pix          = 0;
    recs(k).e_v_pix          = 0;
    recs(k).sigma_fit_u_pix  = sigma_used_u;
    recs(k).sigma_fit_v_pix  = sigma_used_v;
    recs(k).sigma_used_u_pix = sigma_used_u;
    recs(k).sigma_used_v_pix = sigma_used_v;
    recs(k).kappa_u          = 1;
    recs(k).kappa_v          = 1;
    recs(k).success          = true;
    recs(k).low_observability = false;
    recs(k).elapsed_s        = 0;
end
end
