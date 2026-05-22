function save_results(output_dir, all_frame_sets, stats_table, test_cfg, cfg, t_elapsed_s)
% save_results  把测试结果保存为 MAT + CSV + 日志.
%
%   save_results(output_dir, all_frame_sets, stats_table, test_cfg, cfg, t_elapsed_s)
%
% 输入:
%   output_dir       char, 输出目录 (调用方已确保存在)
%   all_frame_sets   cell array, 每个元素是一个 frame_set
%   stats_table      table, 来自 compute_statistics
%   test_cfg         struct, 测试模块配置
%   cfg              struct, 原项目 cfg (作为快照存档, 便于复现)
%   t_elapsed_s      double, 总运行秒数
%
% 输出文件:
%   raw_results.mat        所有 frame_set + stats_table + 两个 cfg 快照
%   stats_table.csv        主统计表 (一行 = 一个 (z, N) 条件)
%   per_frame_table.csv    每帧详细数据 (可选, 由 test_cfg.save_per_frame_csv 控制)
%   run_log.txt            运行日志 (耗时 / cfg 摘要 / 警告统计)

    %% --- 1. MAT 全量存档 ---
    mat_path = fullfile(output_dir, 'raw_results.mat');
    save(mat_path, 'all_frame_sets', 'stats_table', 'test_cfg', 'cfg', ...
                   't_elapsed_s', '-v7.3');
    fprintf('  saved: %s\n', mat_path);

    %% --- 2. stats_table.csv ---
    csv_path = fullfile(output_dir, 'stats_table.csv');
    writetable(stats_table, csv_path);
    fprintf('  saved: %s\n', csv_path);

    %% --- 3. per_frame_table.csv (可选) ---
    if test_cfg.save_per_frame_csv
        per_frame_tbl = build_per_frame_table(all_frame_sets);
        pf_path = fullfile(output_dir, 'per_frame_table.csv');
        writetable(per_frame_tbl, pf_path);
        fprintf('  saved: %s\n', pf_path);
    end

    %% --- 4. run_log.txt ---
    log_path = fullfile(output_dir, 'run_log.txt');
    fid = fopen(log_path, 'w');
    if fid < 0
        warning('save_results:cannot_open_log', ...
                'cannot open %s for writing, skip log', log_path);
        return;
    end
    cleanupObj = onCleanup(@() fclose(fid));

    fprintf(fid, '====== simulation_uncertainty_test run log ======\n');
    fprintf(fid, 'timestamp: %s\n',  char(datetime('now')));
    fprintf(fid, 'elapsed:   %.1f s\n', t_elapsed_s);
    fprintf(fid, 'n_z:       %d\n', numel(test_cfg.z_list_mm));
    fprintf(fid, 'z_list:    [%s] mm\n', num2str(test_cfg.z_list_mm));
    fprintf(fid, 'N_list:    [%s]\n',    num2str(test_cfg.N_frames_list));
    fprintf(fid, 'N_max:     %d\n', test_cfg.N_max);
    fprintf(fid, 'total sim+fit calls: %d\n', ...
            numel(test_cfg.z_list_mm) * test_cfg.N_max);
    fprintf(fid, '\n--- test_cfg ---\n');
    fprintf(fid, 'delta_u_pix:           %.4f\n',  test_cfg.delta_u_pix);
    fprintf(fid, 'delta_v_pix:           %.4f\n',  test_cfg.delta_v_pix);
    fprintf(fid, 'bg_DN:                 %.1f\n',  test_cfg.bg_DN);
    fprintf(fid, 'sigma_noise_DN:        %.2f\n',  test_cfg.sigma_noise_DN);
    fprintf(fid, 'bg_tilt_u_DN_per_pix:  %.3f\n',  test_cfg.bg_tilt_u_DN_per_pix);
    fprintf(fid, 'bg_tilt_v_DN_per_pix:  %.3f\n',  test_cfg.bg_tilt_v_DN_per_pix);
    fprintf(fid, 'window_size_pix:       %d\n',    test_cfg.window_size_pix);
    fprintf(fid, 'enable_tier2:          %d\n',    test_cfg.enable_tier2);
    fprintf(fid, 'seed_base:             %u\n',    test_cfg.seed_base);

    % 各 z 的 QC 通过率 / Tier-2 触发率快照 (取 N=N_max 一行)
    fprintf(fid, '\n--- per-z summary (at N=N_max) ---\n');
    fprintf(fid, '%6s %12s %12s %12s %12s %12s\n', ...
            'z_mm', 'psf_sigma', 'qc_pass', 'tier2_rate', 'rms_e_u', 'sigma_rep_u');
    tbl_Nmax = stats_table(stats_table.N_frames == test_cfg.N_max, :);
    for i = 1:height(tbl_Nmax)
        fprintf(fid, '%6.2f %12.3f %12.3f %12.3f %12.5f %12.5f\n', ...
            tbl_Nmax.z_mm(i), tbl_Nmax.psf_sigma_pix(i), ...
            tbl_Nmax.qc_pass_rate(i), tbl_Nmax.tier2_trigger_rate(i), ...
            tbl_Nmax.rms_error_u_pix(i), tbl_Nmax.sigma_repeat_u_pix(i));
    end

    fprintf(fid, '\nlog written by simulation_uncertainty_test/save_results.m v1.0\n');
    fprintf('  saved: %s\n', log_path);
end


% =========================================================
function pf_tbl = build_per_frame_table(all_frame_sets)
% 把所有 frame_set 拍平成 per-frame 长表 (每行一帧).

    rows = {};
    for iz = 1:numel(all_frame_sets)
        fs = all_frame_sets{iz};
        for k = 1:fs.N_max
            rows{end+1, 1} = fs.z_mm; %#ok<AGROW>
            rows{end,   2} = k;
            rows{end,   3} = fs.u_c_fitted_pix(k);
            rows{end,   4} = fs.v_c_fitted_pix(k);
            rows{end,   5} = fs.sigma_u_pix(k);
            rows{end,   6} = fs.sigma_v_pix(k);
            rows{end,   7} = fs.u_c_fitted_pix(k) - fs.u_true_pix;
            rows{end,   8} = fs.v_c_fitted_pix(k) - fs.v_true_pix;
            rows{end,   9} = fs.qc_pass_arr(k);
            rows{end,  10} = fs.qc_reason_arr{k};
            rows{end,  11} = fs.n_rings_arr(k);
            rows{end,  12} = fs.rms_fit_pix_arr(k);
            rows{end,  13} = fs.tier2_used_arr(k);
            rows{end,  14} = fs.psf_sigma_pix;
        end
    end

    pf_tbl = cell2table(rows, 'VariableNames', { ...
        'z_mm', 'frame_id', 'u_c_pix', 'v_c_pix', ...
        'sigma_u_pix', 'sigma_v_pix', 'err_u_pix', 'err_v_pix', ...
        'qc_pass', 'qc_reason', 'n_rings', 'rms_fit_pix', ...
        'tier2_used', 'psf_sigma_pix'});
end
