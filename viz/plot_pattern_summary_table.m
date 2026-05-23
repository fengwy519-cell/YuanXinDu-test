function plot_pattern_summary_table(results, truth, output_dir)
% plot_pattern_summary_table - 多 pattern 远心度反算结果汇总
%
% 输入:
%   results        cell array {1xN}, 每元素是 run_pattern_telecentricity 输出
%   truth          struct, 共享真值 (用于误差栏对比)
%   output_dir     char, 输出目录
%
% 产物:
%   <output_dir>/summary_table.csv         结构化数据
%   <output_dir>/summary_table.md          Markdown 报告
%   <output_dir>/summary_theta_xy.png      bar chart: 各 pattern 反算 θ_x/θ_y vs truth
%   <output_dir>/summary_theta_err.png     |Δθ| 误差柱状图

    if ~exist(output_dir, 'dir'), mkdir(output_dir); end

    N = numel(results);

    pat_names = cell(1, N);
    theta_x_rec = nan(1, N);
    theta_y_rec = nan(1, N);
    sigma_x     = nan(1, N);
    sigma_y     = nan(1, N);
    U_k2        = nan(1, N);
    rms_resid_u = nan(1, N);
    rms_resid_v = nan(1, N);
    qc_pass     = false(1, N);
    qc_reason   = cell(1, N);
    verdict     = cell(1, N);
    window_pix  = nan(1, N);
    field_u_arr = nan(1, N);
    field_v_arr = nan(1, N);

    for k = 1:N
        r = results{k};
        pat_names{k}    = r.pattern_name;
        qc_pass(k)      = logical(r.qc_pass);
        qc_reason{k}    = r.qc_reason;
        verdict{k}      = r.verdict_str;
        window_pix(k)   = r.window_pix;
        field_u_arr(k)  = r.field_uv.u_sensor_pix;
        field_v_arr(k)  = r.field_uv.v_sensor_pix;

        if r.qc_pass
            theta_x_rec(k) = r.theta_x_recovered_mrad;
            theta_y_rec(k) = r.theta_y_recovered_mrad;
            sigma_x(k)     = r.sigma_theta_x_mrad;
            sigma_y(k)     = r.sigma_theta_y_mrad;
            if ~isempty(r.summary) && isstruct(r.summary)
                if isfield(r.summary, 'U_raw_k2_mrad')
                    U_k2(k) = r.summary.U_raw_k2_mrad;
                end
            end
            if ~isempty(r.all_fres)
                rms_resid_u(k) = r.all_fres(1).rms_resid_u_pix;
                rms_resid_v(k) = r.all_fres(1).rms_resid_v_pix;
            end
        end
    end

    truth_x = truth.theta_x_obj_truth_mrad;
    truth_y = truth.theta_y_obj_truth_mrad;
    err_x = theta_x_rec - truth_x;
    err_y = theta_y_rec - truth_y;

    % -------- CSV --------
    csv_path = fullfile(output_dir, 'summary_table.csv');
    fid = fopen(csv_path, 'w');
    if fid > 0
        fprintf(fid, ['pattern,field_u_pix,field_v_pix,window_pix,', ...
                      'theta_x_truth_mrad,theta_y_truth_mrad,', ...
                      'theta_x_rec_mrad,theta_y_rec_mrad,', ...
                      'err_theta_x_mrad,err_theta_y_mrad,', ...
                      'sigma_theta_x_mrad,sigma_theta_y_mrad,', ...
                      'U_k2_mrad,rms_resid_u_pix,rms_resid_v_pix,', ...
                      'qc_pass,verdict,qc_reason\n']);
        for k = 1:N
            fprintf(fid, '%s,%.2f,%.2f,%d,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%d,%s,%s\n', ...
                pat_names{k}, field_u_arr(k), field_v_arr(k), window_pix(k), ...
                truth_x, truth_y, ...
                theta_x_rec(k), theta_y_rec(k), ...
                err_x(k), err_y(k), ...
                sigma_x(k), sigma_y(k), U_k2(k), ...
                rms_resid_u(k), rms_resid_v(k), ...
                double(qc_pass(k)), verdict{k}, qc_reason{k});
        end
        fclose(fid);
    end

    % -------- Markdown --------
    md_path = fullfile(output_dir, 'summary_table.md');
    fid = fopen(md_path, 'w');
    if fid > 0
        fprintf(fid, '# Multi-pattern Telecentricity Recovery Summary\n\n');
        fprintf(fid, '**Truth**: θ_x = %.4f mrad, θ_y = %.4f mrad\n\n', truth_x, truth_y);
        fprintf(fid, '| pattern | field (u,v) | window | θ_x_rec | θ_y_rec | err θ_x | err θ_y | σ_θ_x | σ_θ_y | U_k2 | rms_u | qc | verdict |\n');
        fprintf(fid, '|---|---|---|---|---|---|---|---|---|---|---|---|---|\n');
        for k = 1:N
            fprintf(fid, '| %s | (%.0f,%.0f) | %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n', ...
                pat_names{k}, field_u_arr(k), field_v_arr(k), window_pix(k), ...
                num_str(theta_x_rec(k)), num_str(theta_y_rec(k)), ...
                num_str(err_x(k)),  num_str(err_y(k)), ...
                num_str(sigma_x(k)), num_str(sigma_y(k)), num_str(U_k2(k)), ...
                num_str(rms_resid_u(k)), ...
                ternary(qc_pass(k),'PASS','FAIL'), ...
                verdict{k});
        end
        fclose(fid);
    end

    % -------- 图 1: 反算 θ_x / θ_y vs truth --------
    fig = figure('Visible', 'off', 'Position', [100, 100, 900, 400]);
    subplot(1, 2, 1);
    bar(theta_x_rec); hold on;
    yline(truth_x, 'r--', 'LineWidth', 1.4, ...
          'Label', sprintf('truth = %.3f', truth_x));
    set(gca, 'XTick', 1:N, 'XTickLabel', pat_names);
    ylabel('\theta_x recovered (mrad)');
    title('Per-pattern \theta_x recovery');
    grid on;

    subplot(1, 2, 2);
    bar(theta_y_rec); hold on;
    yline(truth_y, 'r--', 'LineWidth', 1.4, ...
          'Label', sprintf('truth = %.3f', truth_y));
    set(gca, 'XTick', 1:N, 'XTickLabel', pat_names);
    ylabel('\theta_y recovered (mrad)');
    title('Per-pattern \theta_y recovery');
    grid on;
    saveas(fig, fullfile(output_dir, 'summary_theta_xy.png'));
    close(fig);

    % -------- 图 2: |Δθ| 误差 --------
    fig = figure('Visible', 'off', 'Position', [100, 100, 900, 360]);
    err_mag = hypot(err_x, err_y);
    bar(err_mag);
    set(gca, 'XTick', 1:N, 'XTickLabel', pat_names);
    ylabel('|\theta_{rec} - \theta_{truth}| (mrad)');
    title('Per-pattern recovery error magnitude');
    grid on;
    saveas(fig, fullfile(output_dir, 'summary_theta_err.png'));
    close(fig);
end


function s = num_str(x)
    if isnan(x), s = '—'; else, s = sprintf('%.4f', x); end
end

function s = ternary(cond, a, b)
    if cond, s = a; else, s = b; end
end
