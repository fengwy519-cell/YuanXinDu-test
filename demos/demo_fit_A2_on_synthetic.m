function demo_fit_A2_on_synthetic(output_dir_base)
% demo_fit_A2_on_synthetic  在合成 A2 patch 上端到端跑 fit_A2_center.
%
%   demo_fit_A2_on_synthetic()
%   demo_fit_A2_on_synthetic(output_dir_base)
%
% 跑多 z (0, ±0.5, ±1.5 mm) × n_seeds 帧,
% 报告各级 (中心误差, 不确定度, n_rings, qc_pass率).
%
% 这是拟合侧自洽的演示, 不是集成侧端到端 (集成侧另跑).
% 输出:
%   - <out>/demo_summary.txt
%   - <out>/demo_results.mat   (所有原始 result + truth)
%
% v0.1.1, 2026-05-19.

    if nargin < 1
        output_dir_base = 'output';
    end
    out_dir = ensure_output_dir(output_dir_base, 'demo_fit_A2_on_synthetic');
    fprintf('[demo_fit_A2_on_synthetic] output dir: %s\n', out_dir);

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));
    addpath(fullfile(proj_root, 'viz'));
    addpath(genpath(fullfile(proj_root, 'tests')));

    cfg = cfg_default();
    cfg.fit_window_pix = 512;

    % ---- 实验设计 ----
    z_list_mm = [-1.5, -0.5, 0, 0.5, 1.5];
    n_seeds   = 8;
    win_pix   = 512;
    center_nom = (win_pix + 1) / 2;
    jitter_pix = 0.4;

    n_total = numel(z_list_mm) * n_seeds;

    % ---- 真值 (跨 z 复用同一组 jitter, 模拟同一物理中心) ----
    rng(uint32(20260519));
    du_list_template = (rand(n_seeds, 1) - 0.5) * 2 * jitter_pix;
    dv_list_template = (rand(n_seeds, 1) - 0.5) * 2 * jitter_pix;

    % ---- 累积容器 ----
    all_results(n_total)  = struct();   %#ok<*AGROW>
    all_truth(n_total)    = struct();
    all_z_mm              = zeros(n_total, 1);
    all_seed_id           = zeros(n_total, 1);

    idx = 0;
    for iz = 1:numel(z_list_mm)
        z_mm = z_list_mm(iz);
        for k = 1:n_seeds
            idx = idx + 1;

            params = struct();
            params.u_true_pix           = center_nom + du_list_template(k);
            params.v_true_pix           = center_nom + dv_list_template(k);
            params.z_defocus_mm         = z_mm;
            params.bg_DN                = 2500;
            params.bg_tilt_u_DN_per_pix = 0.5;
            params.bg_tilt_v_DN_per_pix = -0.3;
            params.sigma_noise_DN       = 20;
            params.window_size_pix      = win_pix;
            params.seed                 = uint32(500000 + iz * 1000 + k);

            patch = make_synthetic_A2_for_test(params, cfg);

            try
                result = fit_A2_center(patch.I_DN, center_nom, center_nom, cfg);
                crashed = false;
            catch ME
                fprintf('  [z=%+.1f seed=%d] CRASH: %s\n', z_mm, k, ME.message);
                result = struct('u_c_pix', NaN, 'v_c_pix', NaN, ...
                                'sigma_center_u_pix', NaN, 'sigma_center_v_pix', NaN, ...
                                'scale_pix_per_um', NaN, 'rms_fit_pix', NaN, ...
                                'n_edge_points', 0, 'n_rings_detected', 0, ...
                                'n_rings_paired_unresolved', 0, ...
                                'qc_pass', false, ...
                                'qc_reason', sprintf('CRASH: %s', ME.message), ...
                                'diagnostics', struct());
                crashed = true;
            end

            all_results(idx) = result;
            all_truth(idx)   = struct( ...
                'u_true_pix', params.u_true_pix, ...
                'v_true_pix', params.v_true_pix, ...
                'psf_sigma_used_pix', patch.psf_sigma_used_pix, ...
                'crashed', crashed);
            all_z_mm(idx)    = z_mm;
            all_seed_id(idx) = k;
        end
    end

    % ---- 汇总分析 (按 z 分组) ----
    fprintf('\n========== Summary (per z) ==========\n');
    fprintf('  z(mm)  | psf_sig | n_seeds | qc_pass | mean|u_err| | mean|v_err| | mean(n_rings) | mean(n_unres)\n');
    fprintf('  -------+---------+---------+---------+-------------+-------------+---------------+--------------\n');

    summary_rows = {};
    for iz = 1:numel(z_list_mm)
        z_mm = z_list_mm(iz);
        mask = (all_z_mm == z_mm);
        idx_z = find(mask);
        n_z = numel(idx_z);

        u_err_z   = zeros(n_z, 1);
        v_err_z   = zeros(n_z, 1);
        qc_z      = false(n_z, 1);
        n_rings_z = zeros(n_z, 1);
        n_unres_z = zeros(n_z, 1);
        psf_sig_z = zeros(n_z, 1);

        for j = 1:n_z
            r = all_results(idx_z(j));
            t = all_truth(idx_z(j));
            u_err_z(j)   = r.u_c_pix - t.u_true_pix;
            v_err_z(j)   = r.v_c_pix - t.v_true_pix;
            qc_z(j)      = r.qc_pass;
            n_rings_z(j) = r.n_rings_detected;
            n_unres_z(j) = r.n_rings_paired_unresolved;
            psf_sig_z(j) = t.psf_sigma_used_pix;
        end

        mean_psf_sig = mean(psf_sig_z);
        n_qc_pass    = sum(qc_z);
        mean_uerr    = mean(abs(u_err_z), 'omitnan');
        mean_verr    = mean(abs(v_err_z), 'omitnan');
        mean_rings   = mean(n_rings_z);
        mean_unres   = mean(n_unres_z);

        fprintf('  %+5.2f  | %6.2f  |   %2d    |   %2d    |   %.5f   |   %.5f   |    %.2f       |    %.2f\n', ...
            z_mm, mean_psf_sig, n_z, n_qc_pass, ...
            mean_uerr, mean_verr, mean_rings, mean_unres);

        summary_rows{end+1} = sprintf( ...
            'z=%+.2f mm  psf_sig=%.2f pix  n=%d  qc_pass=%d  mean|u|=%.5f  mean|v|=%.5f  rings=%.2f  unres=%.2f', ...
            z_mm, mean_psf_sig, n_z, n_qc_pass, mean_uerr, mean_verr, mean_rings, mean_unres);
    end

    % ---- 保存数据 ----
    save(fullfile(out_dir, 'demo_results.mat'), ...
        'all_results', 'all_truth', 'all_z_mm', 'all_seed_id', ...
        'z_list_mm', 'n_seeds', 'win_pix');

    summary_path = fullfile(out_dir, 'demo_summary.txt');
    fid = fopen(summary_path, 'w');
    if fid > 0
        fprintf(fid, 'demo_fit_A2_on_synthetic summary (v0.1.1)\n');
        fprintf(fid, '  n_total = %d  (z_list=%s, n_seeds=%d)\n', ...
                n_total, mat2str(z_list_mm), n_seeds);
        fprintf(fid, '\n');
        for i = 1:numel(summary_rows)
            fprintf(fid, '%s\n', summary_rows{i});
        end
        fclose(fid);
    end

    fprintf('\n  summary saved to: %s\n', summary_path);
    fprintf('  raw data saved to: %s\n', fullfile(out_dir, 'demo_results.mat'));
    fprintf('[demo_fit_A2_on_synthetic] done\n');
end
