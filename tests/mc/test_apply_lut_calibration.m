function test_apply_lut_calibration(test_output_dir_base)
% test_apply_lut_calibration  (Task 5D self-validation) 单元测试
%
% 用合成 records (已知分布) 验证:
%   T1  应用 κ=2 后 sigma_used = 2*sigma_fit (在 σ_mc_floor / σ_floor 之上)
%   T2  σ_mc_floor 作为 floor 生效 (κ·σ_fit 较小时)
%   T3  σ_floor 作为最低保底
%   T4  success=false / sigma_fit=NaN 的 record 不动
%   T5  insufficient_samples cell 对应 records 不动
%   T6  匹配不到 cell (pattern/z 不在 coverage) 不动
%   T7  end-to-end: post-κ coverage 的 κ_post ≈ 1 (自洽)
%
% 跑得快 (<1s), 不依赖 fit_template_center.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'apply_lut_calibration');

    cfg = cfg_default();
    cfg.sigma_floor_pix = 1e-4;

    %% ===== T1: κ=2 应用 =====
    recs = synth_recs('A2', 0, 10, 0.01, 0.01, true, false);
    cov = synth_cov('A2', 0, 2.0, 2.0, 0, 0, false);
    recs_cal = apply_lut_calibration_to_records(recs, cov, cfg);
    for k = 1:numel(recs_cal)
        % expected: sigma_used = max(2*0.01, 0, 1e-4) = 0.02
        assert(abs(recs_cal(k).sigma_used_u_pix - 0.02) < 1e-12, ...
            'T1: sigma_used_u=%.6f expected 0.02', recs_cal(k).sigma_used_u_pix);
        assert(recs_cal(k).kappa_u == 2.0, 'T1: kappa_u updated');
        assert(recs_cal(k).sigma_fit_u_pix == 0.01, 'T1: sigma_fit unchanged');
    end
    fprintf('  T1 κ=2:                sigma_used 2*σ_fit=%.4f  PASS\n', ...
        recs_cal(1).sigma_used_u_pix);

    %% ===== T2: σ_mc_floor floor 生效 =====
    recs = synth_recs('A2', 0, 10, 0.005, 0.005, true, false);
    cov = synth_cov('A2', 0, 1.0, 1.0, 0.03, 0.03, false);   % κ=1, mc=0.03 > σ_fit
    recs_cal = apply_lut_calibration_to_records(recs, cov, cfg);
    for k = 1:numel(recs_cal)
        % max(1*0.005, 0.03, 1e-4) = 0.03
        assert(abs(recs_cal(k).sigma_used_u_pix - 0.03) < 1e-12, ...
            'T2: sigma_used=%.6f expected 0.03', recs_cal(k).sigma_used_u_pix);
    end
    fprintf('  T2 σ_mc_floor 顶死:     sigma_used=0.030 (> κ·σ_fit=0.005)  PASS\n');

    %% ===== T3: σ_floor 最低保底 =====
    recs = synth_recs('A2', 0, 10, 1e-8, 1e-8, true, false);
    cov = synth_cov('A2', 0, 1.0, 1.0, 0, 0, false);
    recs_cal = apply_lut_calibration_to_records(recs, cov, cfg);
    for k = 1:numel(recs_cal)
        % max(1e-8, 0, 1e-4) = 1e-4
        assert(abs(recs_cal(k).sigma_used_u_pix - 1e-4) < 1e-15, ...
            'T3: sigma_used=%g expected 1e-4', recs_cal(k).sigma_used_u_pix);
    end
    fprintf('  T3 σ_floor 兜底:         sigma_used=1e-4  PASS\n');

    %% ===== T4: success=false 不动 =====
    recs = synth_recs('A2', 0, 10, 0.01, 0.01, true, false);
    recs(3).success = false;
    recs(5).sigma_fit_u_pix = NaN;
    cov = synth_cov('A2', 0, 2.0, 2.0, 0, 0, false);
    orig_3 = recs(3).sigma_used_u_pix;
    orig_5 = recs(5).sigma_used_u_pix;
    recs_cal = apply_lut_calibration_to_records(recs, cov, cfg);
    assert(recs_cal(3).sigma_used_u_pix == orig_3, ...
        'T4: success=false record should be untouched');
    assert(isequaln(recs_cal(5).sigma_used_u_pix, orig_5), ...
        'T4: NaN sigma_fit record should be untouched');
    % 其他正常 record 应该应用了 κ
    assert(abs(recs_cal(1).sigma_used_u_pix - 0.02) < 1e-12, ...
        'T4: normal record should be calibrated');
    fprintf('  T4 success/NaN skip:    normal records 校准 / 异常不动  PASS\n');

    %% ===== T5: insufficient_samples cell 不动 =====
    recs = synth_recs('A2', 0, 10, 0.01, 0.01, true, false);
    cov = synth_cov('A2', 0, 5.0, 5.0, 0, 0, true);   % insufficient=true
    orig = [recs.sigma_used_u_pix];
    recs_cal = apply_lut_calibration_to_records(recs, cov, cfg);
    new = [recs_cal.sigma_used_u_pix];
    assert(isequal(orig, new), ...
        'T5: insufficient cell should leave records sigma_used unchanged');
    fprintf('  T5 insufficient skip:   records sigma_used 全不动  PASS\n');

    %% ===== T6: pattern 不匹配 不动 =====
    recs = synth_recs('A2', 0, 10, 0.01, 0.01, true, false);
    cov = synth_cov('A9', 0, 5.0, 5.0, 0, 0, false);   % pattern A9 不存在
    orig = [recs.sigma_used_u_pix];
    recs_cal = apply_lut_calibration_to_records(recs, cov, cfg);
    new = [recs_cal.sigma_used_u_pix];
    assert(isequal(orig, new), 'T6: unmatched pattern should leave records unchanged');
    fprintf('  T6 no match skip:       A2 record vs A9 LUT, sigma_used 不动  PASS\n');

    %% ===== T7: end-to-end self-validation (post-κ → κ_post ≈ 1) =====
    rng(20260528, 'twister');
    n = 3000;
    sigma_true = 0.10;
    sigma_fit  = 0.05;     % 故意低估 2 倍
    recs = synth_recs('A2', 0, n, sigma_fit, sigma_fit, true, false);
    for k = 1:n
        recs(k).e_u_pix = sigma_true * randn();
        recs(k).e_v_pix = sigma_true * randn();
    end
    cov_raw = compute_mc_coverage(recs);
    assert(abs(cov_raw.kappa_u - 2.0) < 0.1, ...
        'T7 setup: κ_raw=%.3f expected ~2.0', cov_raw.kappa_u);
    % apply LUT
    recs_cal = apply_lut_calibration_to_records(recs, cov_raw, cfg);
    cov_post = compute_mc_coverage(recs_cal);
    % 应用 κ 后, mean(r²)=1 严格成立 → κ_post=max(1,1)=1
    assert(abs(cov_post.kappa_u - 1.0) < 1e-6, ...
        'T7: post-κ κ_post_u=%.6f expected 1.0', cov_post.kappa_u);
    assert(abs(cov_post.kappa_v - 1.0) < 1e-6, ...
        'T7: post-κ κ_post_v=%.6f expected 1.0', cov_post.kappa_v);
    % cov_1σ 应 ≈ 0.683 (高斯)
    assert(abs(cov_post.coverage_1sigma_u - 0.683) < 0.03, ...
        'T7: post-κ cov_1σ_u=%.3f far from 0.683', cov_post.coverage_1sigma_u);
    fprintf('  T7 e2e self-validation: κ_raw=%.3f κ_post=%.3f post-cov1σ=%.3f (theory 0.683)  PASS\n', ...
        cov_raw.kappa_u, cov_post.kappa_u, cov_post.coverage_1sigma_u);

    fprintf('test_apply_lut_calibration: PASSED (T1-T7)\n');

end


% =========================================================================
function recs = synth_recs(pat, z_mm, n, sigma_fit_u, sigma_fit_v, success, low_obs)
% n 条合成 record, 字段 = make_mc_record_template, 默认 e_u/v=0, sigma_used=σ_fit
job = struct('job_idx', uint32(1), 'pattern', pat, 'z_mm', z_mm, ...
    'sigma_noise_DN', 0, 'phase_u_pix', 0, 'phase_v_pix', 0, 'seed', uint32(1));
tmpl = make_mc_record_template(job);
recs = repmat(tmpl, n, 1);
for k = 1:n
    recs(k).job_idx           = uint32(k);
    recs(k).pattern           = pat;
    recs(k).z_mm              = z_mm;
    recs(k).seed              = uint32(k);
    recs(k).e_u_pix           = 0;
    recs(k).e_v_pix           = 0;
    recs(k).sigma_fit_u_pix   = sigma_fit_u;
    recs(k).sigma_fit_v_pix   = sigma_fit_v;
    recs(k).sigma_used_u_pix  = sigma_fit_u;   % MC 跑时的"裸"σ_used
    recs(k).sigma_used_v_pix  = sigma_fit_v;
    recs(k).kappa_u           = 1;
    recs(k).kappa_v           = 1;
    recs(k).success           = success;
    recs(k).low_observability = low_obs;
end
end


function c = synth_cov(pat, z_mm, kappa_u, kappa_v, std_u, std_v, insufficient)
c = struct( ...
    'pattern',                   pat, ...
    'z_mm',                      z_mm, ...
    'n_seeds_input',             uint32(100), ...
    'n_seeds_used',              uint32(100), ...
    'n_seeds_dropped_error',     uint32(0), ...
    'n_seeds_dropped_low_obs',   uint32(0), ...
    'insufficient_samples',      insufficient, ...
    'bias_u_pix',                0, ...
    'bias_v_pix',                0, ...
    'std_u_pix',                 std_u, ...
    'std_v_pix',                 std_v, ...
    'rmse_u_pix',                std_u, ...
    'rmse_v_pix',                std_v, ...
    'mean_sigma_used_u_pix',     0.01, ...
    'mean_sigma_used_v_pix',     0.01, ...
    'coverage_1sigma_u',         0.5, ...
    'coverage_1sigma_v',         0.5, ...
    'coverage_2sigma_u',         0.9, ...
    'coverage_2sigma_v',         0.9, ...
    'kappa_u',                   kappa_u, ...
    'kappa_v',                   kappa_v, ...
    'mahal_method',              'sample_cov', ...
    'coverage_95_ellipse',       0.9, ...
    'low_obs_rate',              0, ...
    'error_rate',                0);
end
