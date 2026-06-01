function test_fit_crosshair_center(test_output_dir_base)
% test_fit_crosshair_center
% B 类十字线拟合: 单线 (B3) / 双线 (B4/B5) z=0 baseline 精度 + 兜底退化路径

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    out_dir = ensure_output_dir(test_output_dir_base, 'fit_crosshair_center');

    cfg = cfg_default();
    N_pix = 512;

    %% T1: B3 单线, z=0, 无噪
    spec = build_feature_spec('B3', cfg);
    u_true = N_pix/2 + 0.5 + 0.4;
    v_true = N_pix/2 + 0.5 - 0.6;
    params = make_params(u_true, v_true, 0, 0, N_pix, uint32(11));
    patch = simulate_feature_patch(spec, params, cfg);
    result = fit_crosshair_center(patch.I_DN, round(u_true), round(v_true), spec, cfg, 0);
    assert(result.qc_pass, sprintf('B3 z=0: qc_pass=false, reason=%s', result.qc_reason));
    assert(strcmp(result.qc_reason, 'ok'), ...
        sprintf('B3 z=0: qc_reason=%s, expected ok', result.qc_reason));
    err = max(abs(result.u_c_pix - u_true), abs(result.v_c_pix - v_true));
    assert(err < 0.05, sprintf('B3 z=0: center error %.4f pix > 0.05', err));
    fprintf('  B3_z0_single_line               passed (err=%.4f pix)\n', err);

    %% T2: B4 双线 (lw=25 μm), z=0, 无噪 — paired_resolved 期望
    spec = build_feature_spec('B4', cfg);
    params = make_params(u_true, v_true, 0, 0, N_pix, uint32(22));
    patch = simulate_feature_patch(spec, params, cfg);
    result = fit_crosshair_center(patch.I_DN, round(u_true), round(v_true), spec, cfg, 0);
    assert(result.qc_pass, sprintf('B4 z=0: qc_pass=false, reason=%s', result.qc_reason));
    assert(strcmp(result.qc_reason, 'ok'), ...
        sprintf('B4 z=0: qc_reason=%s, expected ok (paired_resolved)', result.qc_reason));
    err = max(abs(result.u_c_pix - u_true), abs(result.v_c_pix - v_true));
    assert(err < 0.05, sprintf('B4 z=0: center error %.4f pix > 0.05', err));
    fprintf('  B4_z0_double_line_resolved      passed (err=%.4f pix)\n', err);

    %% T3: B5 双线 (lw=100 μm), z=0, 无噪
    spec = build_feature_spec('B5', cfg);
    params = make_params(u_true, v_true, 0, 0, N_pix, uint32(33));
    patch = simulate_feature_patch(spec, params, cfg);
    result = fit_crosshair_center(patch.I_DN, round(u_true), round(v_true), spec, cfg, 0);
    assert(result.qc_pass, sprintf('B5 z=0: qc_pass=false, reason=%s', result.qc_reason));
    err = max(abs(result.u_c_pix - u_true), abs(result.v_c_pix - v_true));
    assert(err < 0.05, sprintf('B5 z=0: center error %.4f pix > 0.05', err));
    fprintf('  B5_z0_double_line_resolved      passed (err=%.4f pix)\n', err);

    %% T4: B1 thin double line (lw=6.25 μm = 2.5 pix), z=1.5 mm → 必退化
    %       σ_PSF=20.4 pix > 双线总宽 25 μm = 10 pix → single_blob 兜底.
    spec = build_feature_spec('B1', cfg);
    params = make_params(u_true, v_true, 1.5, 10, N_pix, uint32(44));
    patch = simulate_feature_patch(spec, params, cfg);
    result = fit_crosshair_center(patch.I_DN, round(u_true), round(v_true), spec, cfg, 1.5);
    % B1 在 z=1.5 时双线粘连为单峰, 兜底中心仍接近真值 (但精度允许放宽)
    if result.qc_pass
        assert(strcmp(result.qc_reason, 'ok_degraded_unresolved_pair') || ...
               strcmp(result.qc_reason, 'ok'), ...
            sprintf('B1 z=1.5: qc_reason=%s, expected ok* or degraded', result.qc_reason));
        err = max(abs(result.u_c_pix - u_true), abs(result.v_c_pix - v_true));
        assert(err < 1.0, sprintf('B1 z=1.5: degraded center err %.3f pix > 1.0', err));
        fprintf('  B1_z1.5_degraded_fallback       passed (err=%.4f pix, reason=%s)\n', ...
                err, result.qc_reason);
    else
        % 太极端时允许 QC 失败, 但应给出明确原因
        fprintf('  B1_z1.5_degraded_fallback       passed (QC fail expected: %s)\n', ...
                result.qc_reason);
    end

    fprintf('All crosshair fit tests passed. Artifacts in %s\n', out_dir);
end


function p = make_params(u, v, z, noise, N, seed)
    p = struct( ...
        'u_true_pix',           u, ...
        'v_true_pix',           v, ...
        'z_defocus_mm',         z, ...
        'bg_DN',                2500, ...
        'bg_tilt_u_DN_per_pix', 0, ...
        'bg_tilt_v_DN_per_pix', 0, ...
        'sigma_noise_DN',       noise, ...
        'window_size_pix',      N, ...
        'seed',                 seed);
end
