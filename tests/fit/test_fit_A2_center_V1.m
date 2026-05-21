function test_fit_A2_center_V1(output_dir_base)
% test_fit_A2_center_V1  V1 级验收: z=0, sigma_noise=20 DN, 默认 tilt.
%
%   test_fit_A2_center_V1()
%   test_fit_A2_center_V1(output_dir_base)
%
% 验收标准 (背景文档 §10):
%   - 中心误差 max(|u_err|, |v_err|) < 0.02 pix
%   - n_rings_detected == 7
%   - qc_pass == true
%   - n_rings_paired_unresolved == 0 (z=0 时 R5/R6 几何可分)
%
% 数值断言: n_repeats 次随机种子, 全部通过.
%
% v0.1.1, 2026-05-19.

    if nargin < 1
        output_dir_base = 'output/test_artifacts';
    end
    out_dir = ensure_output_dir(output_dir_base, 'test_fit_A2_center_V1');
    fprintf('[test_fit_A2_center_V1] output dir: %s\n', out_dir);

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fullfile(pwd, '..', '..');
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    cfg = cfg_default();
    cfg.fit_window_pix = 512;

    n_repeats = 8;
    win_pix   = 512;
    center_nom = (win_pix + 1) / 2;
    jitter_pix = 0.4;

    rng(uint32(20260519 + 1));     % 与 V0 隔离
    du_list = (rand(n_repeats, 1) - 0.5) * 2 * jitter_pix;
    dv_list = (rand(n_repeats, 1) - 0.5) * 2 * jitter_pix;

    err_u_list = zeros(n_repeats, 1);
    err_v_list = zeros(n_repeats, 1);
    n_rings_list = zeros(n_repeats, 1);
    qc_pass_list = false(n_repeats, 1);
    sigma_u_list = zeros(n_repeats, 1);
    sigma_v_list = zeros(n_repeats, 1);

    err_threshold_pix = 0.02;

    for k = 1:n_repeats
        params = struct();
        params.u_true_pix           = center_nom + du_list(k);
        params.v_true_pix           = center_nom + dv_list(k);
        params.z_defocus_mm         = 0;
        params.bg_DN                = 2500;
        params.bg_tilt_u_DN_per_pix = 0.5;      % 默认轻微 tilt
        params.bg_tilt_v_DN_per_pix = -0.3;
        params.sigma_noise_DN       = 20;
        params.window_size_pix      = win_pix;
        params.seed                 = uint32(200000 + k);

        patch = make_synthetic_A2_for_test(params, cfg);

        result = fit_A2_center(patch.I_DN, center_nom, center_nom, cfg);

        err_u = result.u_c_pix - params.u_true_pix;
        err_v = result.v_c_pix - params.v_true_pix;

        err_u_list(k)    = err_u;
        err_v_list(k)    = err_v;
        n_rings_list(k)  = result.n_rings_detected;
        qc_pass_list(k)  = result.qc_pass;
        sigma_u_list(k)  = result.sigma_center_u_pix;
        sigma_v_list(k)  = result.sigma_center_v_pix;

        fprintf(['  [V1 rep %2d] err=(%.5f, %.5f) pix  ', ...
                 'sigma=(%.5f, %.5f)  n_rings=%d  qc=%d\n'], ...
                k, err_u, err_v, ...
                result.sigma_center_u_pix, result.sigma_center_v_pix, ...
                result.n_rings_detected, result.qc_pass);

        assert(result.qc_pass, ...
            sprintf('V1[%d] qc fail: %s', k, result.qc_reason));
        assert(result.n_rings_detected == 7, ...
            sprintf('V1[%d] 应检出 7 环, 实际 %d', k, result.n_rings_detected));
        assert(result.n_rings_paired_unresolved == 0, ...
            sprintf('V1[%d] paired_unresolved 应为 0, 实际 %d', ...
                    k, result.n_rings_paired_unresolved));
        assert(abs(err_u) < err_threshold_pix, ...
            sprintf('V1[%d] |u_err|=%.5f >= %.3f', ...
                    k, abs(err_u), err_threshold_pix));
        assert(abs(err_v) < err_threshold_pix, ...
            sprintf('V1[%d] |v_err|=%.5f >= %.3f', ...
                    k, abs(err_v), err_threshold_pix));
    end

    fprintf('\n[V1 summary]\n');
    fprintf('  n_repeats          = %d\n', n_repeats);
    fprintf('  mean(|u_err|)      = %.5f pix\n', mean(abs(err_u_list)));
    fprintf('  max (|u_err|)      = %.5f pix\n', max(abs(err_u_list)));
    fprintf('  mean(|v_err|)      = %.5f pix\n', mean(abs(err_v_list)));
    fprintf('  max (|v_err|)      = %.5f pix\n', max(abs(err_v_list)));
    fprintf('  mean(sigma_u)      = %.5f pix\n', mean(sigma_u_list));
    fprintf('  mean(sigma_v)      = %.5f pix\n', mean(sigma_v_list));
    fprintf('  阈值               = %.5f pix\n', err_threshold_pix);

    save(fullfile(out_dir, 'V1_results.mat'), ...
        'err_u_list', 'err_v_list', 'n_rings_list', 'qc_pass_list', ...
        'sigma_u_list', 'sigma_v_list', ...
        'du_list', 'dv_list', 'err_threshold_pix');

    fprintf('[test_fit_A2_center_V1] PASS\n');
end
