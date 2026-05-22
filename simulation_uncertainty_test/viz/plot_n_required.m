function plot_n_required(stats_table, test_cfg, output_dir, show_fig)
% plot_n_required  画每 z 满足 σ_mean ≤ criterion 所需的最小帧数.
%
%   plot_n_required(stats_table, test_cfg, output_dir)
%
% 输入:
%   stats_table   table, 来自 compute_statistics (含 N_required_u/v/max)
%   test_cfg      struct, 含 criterion_sigma_mean_pix, N_max
%   output_dir    char, PNG 保存目录
%   show_fig      logical, 默认 false
%
% 显示:
%   - 上面板: 条形图, x=z_mm, y=N_required_max (取 u/v 较大者).
%             y 轴 log, 因 z 边缘处可能达千帧量级
%             叠加水平虚线: 常用拍摄帧数 (10, 30, 50, 100)
%             蓝条表示 N_required ≤ N_max (本次仿真可信), 红条表示外推
%   - 下面板: 折线图, u/v 两条, 直观看趋势

    if nargin < 4, show_fig = false; end

    criterion = test_cfg.criterion_sigma_mean_pix;
    N_max     = test_cfg.N_max;

    % 取 N=N_max 行作为 s_u 最佳估计
    tbl = stats_table(stats_table.N_frames == N_max, :);
    tbl = sortrows(tbl, 'z_mm');

    z_list = tbl.z_mm;
    Nreq_u = tbl.N_required_u;
    Nreq_v = tbl.N_required_v;
    Nreq_m = tbl.N_required_max;

    vis = 'off'; if show_fig, vis = 'on'; end
    fh = figure('Visible', vis, 'Position', [100, 100, 900, 700]);

    %% 上: 条形图 (N_required_max), 区分 ≤ N_max (蓝) / > N_max (红, 外推)
    subplot(2, 1, 1);
    hold on; box on; grid on;

    % 处理 NaN: 把 NaN 显示为 0 高度的灰条 (实际不画值)
    valid = ~isnan(Nreq_m);
    if any(valid)
        % 蓝条: N_required ≤ N_max
        mask_blue = valid & (Nreq_m <= N_max);
        if any(mask_blue)
            bar(z_list(mask_blue), Nreq_m(mask_blue), 0.5, ...
                'FaceColor', [0.3 0.5 0.9], 'EdgeColor', [0.1 0.3 0.6], ...
                'DisplayName', sprintf('N\\_req ≤ N\\_max=%d (interpolated)', N_max));
        end
        % 红条: N_required > N_max (外推, 不太可信)
        mask_red = valid & (Nreq_m > N_max);
        if any(mask_red)
            bar(z_list(mask_red), Nreq_m(mask_red), 0.5, ...
                'FaceColor', [0.9 0.3 0.3], 'EdgeColor', [0.6 0.1 0.1], ...
                'DisplayName', sprintf('N\\_req > N\\_max=%d (extrapolated)', N_max));
        end
        % 标数值
        for i = 1:numel(z_list)
            if isnan(Nreq_m(i)), continue; end
            text(z_list(i), max(Nreq_m(i), 1) * 1.15, sprintf('%d', Nreq_m(i)), ...
                'HorizontalAlignment', 'center', 'FontSize', 8);
        end
    end

    % 常用拍摄帧数水平参考线
    for N_ref = [10, 30, 50, 100]
        yline(N_ref, ':', sprintf('N=%d', N_ref), 'Color', [0.5 0.5 0.5], ...
            'LabelHorizontalAlignment', 'right', 'HandleVisibility', 'off');
    end

    set(gca, 'YScale', 'log');
    xlabel('z_{defocus} (mm)');
    ylabel(sprintf('N_{required} (frames)  [\\sigma_{mean} ≤ %.4f pix]', criterion));
    title(sprintf('Required N per z to satisfy \\sigma_{mean} ≤ %.4f pix', criterion));
    legend('Location', 'best', 'FontSize', 8);

    %% 下: u / v 分别看
    subplot(2, 1, 2);
    hold on; box on; grid on;
    semilogy(z_list, Nreq_u, '-o', 'LineWidth', 1.5, 'MarkerFaceColor', 'auto', ...
        'DisplayName', 'N\_required\_u');
    semilogy(z_list, Nreq_v, '-s', 'LineWidth', 1.5, 'MarkerFaceColor', 'auto', ...
        'DisplayName', 'N\_required\_v');
    set(gca, 'YScale', 'log');
    for N_ref = [10, 30, 50, 100]
        yline(N_ref, ':', sprintf('N=%d', N_ref), 'Color', [0.5 0.5 0.5], ...
            'LabelHorizontalAlignment', 'right', 'HandleVisibility', 'off');
    end
    xlabel('z_{defocus} (mm)');
    ylabel('N_{required}');
    title('U / V separately');
    legend('Location', 'best', 'FontSize', 8);

    sgtitle('Required frame count per defocus position (5.1.5 criterion)', 'FontSize', 11);

    save_path = fullfile(output_dir, 'fig_n_required.png');
    print(fh, save_path, '-dpng', '-r150');
    fprintf('  saved: %s\n', save_path);
    if ~show_fig, close(fh); end
end
