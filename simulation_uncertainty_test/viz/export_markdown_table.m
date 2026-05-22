function export_markdown_table(stats_table, output_dir)
% export_markdown_table  把 stats_table 同步导出为 Markdown 表格 (便于贴报告).
%
%   export_markdown_table(stats_table, output_dir)
%
% 输入:
%   stats_table   table, 来自 compute_statistics
%   output_dir    char, 输出目录
%
% 输出:
%   <output_dir>/stats_table.md   GitHub flavored Markdown 表格
%
% 表格列 (节选关键 9 列, 全列见 stats_table.csv):
%   z_mm | N | N_kept | rms_err_u | rms_err_v |
%   sigma_repeat_u | sigma_fit_u | qc_pass | tier2_rate

    md_path = fullfile(output_dir, 'stats_table.md');
    fid = fopen(md_path, 'w');
    if fid < 0
        warning('export_markdown_table:cannot_open', 'cannot write %s', md_path);
        return;
    end
    cleanupObj = onCleanup(@() fclose(fid));

    fprintf(fid, '# Simulation Uncertainty Test — stats_table (excerpt)\n\n');
    fprintf(fid, 'Complete table in stats_table.csv. Units: pix unless noted.\n\n');

    % 表头
    fprintf(fid, '| z (mm) | N | N_kept | RMS_e_u | RMS_e_v | σ_repeat_u | σ_fit_u | QC pass | Tier-2 |\n');
    fprintf(fid, '|---:|---:|---:|---:|---:|---:|---:|---:|---:|\n');

    for i = 1:height(stats_table)
        fprintf(fid, '| %+.2f | %d | %d | %.5f | %.5f | %.5f | %.5f | %.2f | %.2f |\n', ...
            stats_table.z_mm(i), stats_table.N_frames(i), stats_table.N_kept(i), ...
            stats_table.rms_error_u_pix(i), stats_table.rms_error_v_pix(i), ...
            stats_table.sigma_repeat_u_pix(i), stats_table.sigma_fit_u_pix(i), ...
            stats_table.qc_pass_rate(i), stats_table.tier2_trigger_rate(i));
    end

    fprintf(fid, '\n');
    fprintf(fid, '**字段含义**:\n');
    fprintf(fid, '- `RMS_e_u/v` = sqrt(mean((u_c_fit − u_true)^2)), 反映真值误差\n');
    fprintf(fid, '- `σ_repeat` = std 跨帧, 反映实际散布\n');
    fprintf(fid, '- `σ_fit`    = sqrt(mean(σ_center^2)), 算法自报的内禀不确定度\n');
    fprintf(fid, '- `QC pass`  = qc_pass=true 的帧占比\n');
    fprintf(fid, '- `Tier-2`   = qc_reason == ''ok_degraded_R7_only'' 的帧占比\n');
    fprintf('  saved: %s\n', md_path);
end
