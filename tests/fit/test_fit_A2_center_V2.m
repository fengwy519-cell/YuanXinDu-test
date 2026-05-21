function test_fit_A2_center_V2(output_dir_base)
% test_fit_A2_center_V2  V2 级验收: z=±0.5 mm, sigma_noise=20 DN.
%
%   test_fit_A2_center_V2()
%   test_fit_A2_center_V2(output_dir_base)
%
% 验收标准 (背景文档 §10):
%   - 中心误差 max(|u_err|, |v_err|) < 0.03 pix
%   - n_rings_detected >= 6
%   - qc_pass == true
%   - 在 z=0.5 时 sigma_PSF ≈ 6.8 pix, R5/R6 间距 1.56 pix 必粘连,
%     允许 paired_unresolved (即 n_rings_detected ∈ {5, 6, 7})
%   - 至少需要 6 环以保拟合精度
%
% z = +0.5 mm 与 z = -0.5 mm 各跑 n_repeats_per_z 次.
%
% v0.1.1, 2026-05-19.

    if nargin < 1
        output_dir_base = 'output/test_artifacts';
    end
    out_dir = ensure_output_dir(output_dir_base, 'test_fit_A2_center_V2');
    fprintf('[test_fit_A2_center_V2] output dir: %s\n', out_dir);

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

    n_repeats_per_z = 4;
    z_list_mm = [+0.5, -0.5];
    win_pix   = 512;
    center_nom = (win_pix + 1) / 2;
    jitter_pix = 0.4;

    rng(uint32(20260519 + 2));
    n_total = n_repeats_per_z * numel(z_list_mm);
    du_list = (rand(n_total, 1) - 0.5) * 2 * jitter_pix;
    dv_list = (rand(n_total, 1) - 0.5) * 2 * jitter_pix;

    err_u_list = zeros(n_total, 1);
    err_v_list = zeros(n_total, 1);
    n_rings_list = zeros(n_total, 1);
    n_paired_unresolved_list = zeros(n_total, 1);
    qc_pass_list = false(n_total, 1);
    z_used_list = zeros(n_total, 1);

    err_threshold_pix = 0.03;
    min_rings = 6;

    idx = 0;
    for iz = 1:numel(z_list_mm)
        z_mm = z_list_mm(iz);
        for k = 1:n_repeats_per_z
            idx = idx + 1;

            params = struct();
            params.u_true_pix           = center_nom + du_list(idx);
            params.v_true_pix           = center_nom + dv_list(idx);
            params.z_defocus_mm         = z_mm;
            params.bg_DN                = 2500;
            params.bg_tilt_u_DN_per_pix = 0.5;
            params.bg_tilt_v_DN_per_pix = -0.3;
            params.sigma_noise_DN       = 20;
            params.window_size_pix      = win_pix;
            params.seed                 = uint32(300000 + idx);

            patch = make_synthetic_A2_for_test(params, cfg);

            result = fit_A2_center(patch.I_DN, center_nom, center_nom, cfg);

            err_u = result.u_c_pix - params.u_true_pix;
            err_v = result.v_c_pix - params.v_true_pix;

            err_u_list(idx) = err_u;
            err_v_list(idx) = err_v;
            n_rings_list(idx) = result.n_rings_detected;
            n_paired_unresolved_list(idx) = result.n_rings_paired_unresolved;
            qc_pass_list(idx) = result.qc_pass;
            z_used_list(idx) = z_mm;

            fprintf(['  [V2 rep %2d z=%+.1f] err=(%.5f, %.5f) pix  ', ...
                     'n_rings=%d  n_unresolved=%d  qc=%d\n'], ...
                    idx, z_mm, err_u, err_v, ...
                    result.n_rings_detected, ...
                    result.n_rings_paired_unresolved, ...
                    result.qc_pass);

            assert(result.qc_pass, ...
                sprintf('V2[%d z=%+.1f] qc fail: %s', idx, z_mm, result.qc_reason));
            assert(result.n_rings_detected >= min_rings, ...
                sprintf('V2[%d z=%+.1f] n_rings=%d < %d', ...
                        idx, z_mm, result.n_rings_detected, min_rings));
            assert(abs(err_u) < err_threshold_pix, ...
                sprintf('V2[%d z=%+.1f] |u_err|=%.5f >= %.3f', ...
                        idx, z_mm, abs(err_u), err_threshold_pix));
            assert(abs(err_v) < err_threshold_pix, ...
                sprintf('V2[%d z=%+.1f] |v_err|=%.5f >= %.3f', ...
                        idx, z_mm, abs(err_v), err_threshold_pix));
        end
    end

    fprintf('\n[V2 summary]\n');
    fprintf('  n_total       = %d\n', n_total);
    fprintf('  mean(|u_err|) = %.5f pix\n', mean(abs(err_u_list)));
    fprintf('  max (|u_err|) = %.5f pix\n', max(abs(err_u_list)));
    fprintf('  mean(|v_err|) = %.5f pix\n', mean(abs(err_v_list)));
    fprintf('  max (|v_err|) = %.5f pix\n', max(abs(err_v_list)));
    fprintf('  mean(n_rings) = %.2f\n', mean(n_rings_list));
    fprintf('  min (n_rings) = %d\n',   min(n_rings_list));
    fprintf('  阈值          = %.5f pix\n', err_threshold_pix);

    save(fullfile(out_dir, 'V2_results.mat'), ...
        'err_u_list', 'err_v_list', 'n_rings_list', ...
        'n_paired_unresolved_list', 'qc_pass_list', ...
        'z_used_list', 'du_list', 'dv_list', 'err_threshold_pix');

    fprintf('[test_fit_A2_center_V2] PASS\n');
end
