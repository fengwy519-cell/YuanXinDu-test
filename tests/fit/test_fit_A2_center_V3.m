function test_fit_A2_center_V3(output_dir_base)
% test_fit_A2_center_V3  V3 级验收: z=±1.5 mm 大离焦.
%
%   test_fit_A2_center_V3()
%   test_fit_A2_center_V3(output_dir_base)
%
% 验收标准 (背景文档 §10):
%   - 不崩溃 (函数能正常返回 result struct, 不抛 exception)
%   - 中心误差 max(|u_err|, |v_err|) < 0.10 pix (温和阈值)
%   - n_rings_detected >= 4 (cfg.fit_min_rings_required)
%   - allow R5/R6 paired_unresolved (即 n_rings_paired_unresolved ∈ {1, 2} 大多数情况)
%   - qc_pass 不强制要求 true (大离焦下允许 fail), 但需诚实报告
%
% 物理预期 (背景文档 §7):
%   z=1.5: sigma_PSF ≈ 20 pix, R5/R6 间距 1.56 pix 必粘连.
%   该测试主要检查算法鲁棒性, 不强求高精度.
%
% v0.1.1, 2026-05-19.

    if nargin < 1
        output_dir_base = 'output/test_artifacts';
    end
    out_dir = ensure_output_dir(output_dir_base, 'test_fit_A2_center_V3');
    fprintf('[test_fit_A2_center_V3] output dir: %s\n', out_dir);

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

    n_repeats_per_z = 3;
    z_list_mm = [+1.5, -1.5];
    win_pix   = 512;
    center_nom = (win_pix + 1) / 2;
    jitter_pix = 0.3;

    rng(uint32(20260519 + 3));
    n_total = n_repeats_per_z * numel(z_list_mm);
    du_list = (rand(n_total, 1) - 0.5) * 2 * jitter_pix;
    dv_list = (rand(n_total, 1) - 0.5) * 2 * jitter_pix;

    err_u_list = nan(n_total, 1);
    err_v_list = nan(n_total, 1);
    n_rings_list = zeros(n_total, 1);
    n_paired_unresolved_list = zeros(n_total, 1);
    qc_pass_list = false(n_total, 1);
    z_used_list = zeros(n_total, 1);
    no_crash_list = false(n_total, 1);

    err_threshold_pix = 0.10;
    min_rings = cfg.fit_min_rings_required;     % == 4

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
            params.seed                 = uint32(400000 + idx);

            patch = make_synthetic_A2_for_test(params, cfg);

            % ---- 调用 fit_A2_center, 包 try/catch 仅为确认 "不崩溃" 断言 ----
            crashed = false;
            try
                result = fit_A2_center(patch.I_DN, center_nom, center_nom, cfg);
            catch ME
                crashed = true;
                fprintf('  [V3 rep %2d z=%+.1f] CRASHED: %s\n', idx, z_mm, ME.message);
            end
            assert(~crashed, ...
                sprintf('V3[%d z=%+.1f] fit_A2_center 崩溃, 违反 "不崩溃" 验收', ...
                        idx, z_mm));
            no_crash_list(idx) = true;

            err_u = result.u_c_pix - params.u_true_pix;
            err_v = result.v_c_pix - params.v_true_pix;

            err_u_list(idx) = err_u;
            err_v_list(idx) = err_v;
            n_rings_list(idx) = result.n_rings_detected;
            n_paired_unresolved_list(idx) = result.n_rings_paired_unresolved;
            qc_pass_list(idx) = result.qc_pass;
            z_used_list(idx) = z_mm;

            fprintf(['  [V3 rep %2d z=%+.1f] err=(%.5f, %.5f) pix  ', ...
                     'n_rings=%d  n_unresolved=%d  qc=%d  reason=%s\n'], ...
                    idx, z_mm, err_u, err_v, ...
                    result.n_rings_detected, ...
                    result.n_rings_paired_unresolved, ...
                    result.qc_pass, result.qc_reason);

            % --- V3 硬断言: 不崩溃 + 最少环数 ---
            assert(result.n_rings_detected >= min_rings, ...
                sprintf('V3[%d z=%+.1f] n_rings=%d < %d', ...
                        idx, z_mm, result.n_rings_detected, min_rings));

            % --- V3 软断言: 仅在 qc_pass 时检中心精度 ---
            if result.qc_pass
                assert(abs(err_u) < err_threshold_pix, ...
                    sprintf('V3[%d z=%+.1f] qc_pass 但 |u_err|=%.5f >= %.3f', ...
                            idx, z_mm, abs(err_u), err_threshold_pix));
                assert(abs(err_v) < err_threshold_pix, ...
                    sprintf('V3[%d z=%+.1f] qc_pass 但 |v_err|=%.5f >= %.3f', ...
                            idx, z_mm, abs(err_v), err_threshold_pix));
            end
        end
    end

    % --- V3 物理合理性断言: z=±1.5 mm 下 paired_unresolved 应主导 ---
    n_with_unresolved = sum(n_paired_unresolved_list >= 1);
    fprintf('\n  paired_unresolved >= 1 的样本数: %d / %d\n', ...
            n_with_unresolved, n_total);
    assert(n_with_unresolved >= ceil(0.5 * n_total), ...
        sprintf(['V3 物理预期: z=±1.5 mm 下 sigma_PSF≈20 pix, R5/R6 间距 1.56 pix ', ...
                 '应大多数 paired_unresolved, 实际仅 %d/%d, 表明 extract_radial_edges ', ...
                 '可能错误判定单峰为双峰 (peak reuse 漏检)'], ...
                 n_with_unresolved, n_total));

    fprintf('\n[V3 summary]\n');
    fprintf('  n_total                = %d\n', n_total);
    fprintf('  no_crash               = %d / %d\n', sum(no_crash_list), n_total);
    fprintf('  qc_pass                = %d / %d\n', sum(qc_pass_list), n_total);
    fprintf('  mean(n_rings)          = %.2f\n', mean(n_rings_list));
    fprintf('  min (n_rings)          = %d\n',   min(n_rings_list));
    fprintf('  mean(n_paired_unres.)  = %.2f\n', mean(n_paired_unresolved_list));
    fprintf('  阈值                   = %.5f pix (仅 qc_pass 时检查)\n', err_threshold_pix);

    save(fullfile(out_dir, 'V3_results.mat'), ...
        'err_u_list', 'err_v_list', 'n_rings_list', ...
        'n_paired_unresolved_list', 'qc_pass_list', 'no_crash_list', ...
        'z_used_list', 'du_list', 'dv_list', 'err_threshold_pix');

    fprintf('[test_fit_A2_center_V3] PASS\n');
end
