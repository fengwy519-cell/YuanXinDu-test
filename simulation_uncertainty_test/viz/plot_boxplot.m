function plot_boxplot(all_frame_sets, test_cfg, output_dir, show_fig)
% plot_boxplot  对每个 (z, N) 条件画误差箱线图.
%
%   plot_boxplot(all_frame_sets, test_cfg, output_dir)
%
% 输入:
%   all_frame_sets   cell array, 每个元素是 frame_set
%   test_cfg         struct, 来自 config_test
%   output_dir       char, PNG 保存目录
%   show_fig         logical, 默认 false
%
% 显示:
%   - 上面板 u 方向, 下面板 v 方向
%   - x 轴: 按 (z, N) 分组排列, 同一 z 的 4 个 N 紧挨, 不同 z 之间留间隔
%   - y 轴: 单帧误差 e = u_c_fit - u_true (含 qc fail = NaN, 自动跳过)
%   - 自实现箱线图 (避免 Statistics Toolbox 的 boxplot)

    if nargin < 4, show_fig = false; end

    z_list = test_cfg.z_list_mm(:);
    N_list = test_cfg.N_frames_list(:);
    n_z = numel(z_list);
    n_N = numel(N_list);

    % x 坐标布局: 每个 z 占据 n_N + 1 个 unit (留 1 unit 间隔)
    unit_w = 1;
    group_w = n_N * unit_w + 1;       % 含 1 unit 间隔

    vis = 'off'; if show_fig, vis = 'on'; end
    fh = figure('Visible', vis, 'Position', [60, 60, max(1000, group_w*n_z*40), 700]);

    cmap = lines(n_N);

    for iax = 1:2
        subplot(2, 1, iax);
        hold on; grid on; box on;

        xtick_pos = [];
        xtick_lbl = {};

        for iz = 1:n_z
            z = z_list(iz);
            fs = all_frame_sets{iz};
            % 真中心 / 真值
            if iax == 1
                err_all = fs.u_c_fitted_pix - fs.u_true_pix;
            else
                err_all = fs.v_c_fitted_pix - fs.v_true_pix;
            end
            qc_pass = fs.qc_pass_arr;

            for iN = 1:n_N
                N = N_list(iN);
                e = err_all(1:N);
                qp = qc_pass(1:N);
                e_kept = e(qp & ~isnan(e));

                x = (iz - 1) * group_w + iN * unit_w;
                draw_box(x, e_kept, cmap(iN, :), unit_w * 0.7);

                % 第一行 z 块的最后一个 N 处加 z 标签
                if iN == ceil(n_N / 2)
                    xtick_pos(end+1) = x; %#ok<AGROW>
                    xtick_lbl{end+1} = sprintf('z=%+.1f', z); %#ok<AGROW>
                end
            end
        end

        set(gca, 'XTick', xtick_pos, 'XTickLabel', xtick_lbl);
        xtickangle(30);
        if iax == 1
            ylabel('e_u = u_c^{fit} - u_{true} (pix)');
            title('U direction: error distribution per (z, N)');
        else
            ylabel('e_v = v_c^{fit} - v_{true} (pix)');
            title('V direction: error distribution per (z, N)');
        end
        yline(0, 'k-', 'LineWidth', 0.8, 'HandleVisibility', 'off');

        % 颜色图例 (N)
        hLeg = gobjects(n_N, 1);
        for iN = 1:n_N
            hLeg(iN) = patch(NaN, NaN, cmap(iN, :), 'EdgeColor', cmap(iN, :)*0.6, ...
                'DisplayName', sprintf('N=%d', N_list(iN)));
        end
        legend(hLeg, 'Location', 'best', 'FontSize', 8);
    end

    sgtitle('Per-frame error distribution boxplot', 'FontSize', 11);

    save_path = fullfile(output_dir, 'fig_boxplot.png');
    print(fh, save_path, '-dpng', '-r150');
    fprintf('  saved: %s\n', save_path);
    if ~show_fig, close(fh); end
end


% =========================================================
function draw_box(x_center, data, color, w_half)
% 在 x = x_center 处画一个箱体: 中位数, Q1-Q3 矩形, 1.5×IQR 须线, 离群点圆.
%
% data: 1D 向量 (已过滤 NaN)
% w_half: 箱体半宽

    if isempty(data) || numel(data) < 1
        return;
    end

    if numel(data) == 1
        plot(x_center, data, 'o', 'Color', color, 'MarkerFaceColor', color);
        return;
    end

    q1 = quantile(data, 0.25);
    q3 = quantile(data, 0.75);
    med = median(data);
    iqr_v = q3 - q1;
    lo_whisker = max(min(data), q1 - 1.5 * iqr_v);
    hi_whisker = min(max(data), q3 + 1.5 * iqr_v);

    outliers = data(data < lo_whisker | data > hi_whisker);

    % 箱体 (Q1 - Q3 矩形)
    fill([x_center - w_half, x_center + w_half, x_center + w_half, x_center - w_half], ...
         [q1, q1, q3, q3], color, 'FaceAlpha', 0.4, 'EdgeColor', color * 0.6, ...
         'HandleVisibility', 'off');

    % 中位线
    plot([x_center - w_half, x_center + w_half], [med, med], '-', ...
        'Color', color * 0.4, 'LineWidth', 1.5, 'HandleVisibility', 'off');

    % 须线
    plot([x_center, x_center], [q3, hi_whisker], '-', 'Color', color * 0.6, ...
        'HandleVisibility', 'off');
    plot([x_center, x_center], [lo_whisker, q1], '-', 'Color', color * 0.6, ...
        'HandleVisibility', 'off');
    plot([x_center - w_half/2, x_center + w_half/2], [hi_whisker, hi_whisker], '-', ...
        'Color', color * 0.6, 'HandleVisibility', 'off');
    plot([x_center - w_half/2, x_center + w_half/2], [lo_whisker, lo_whisker], '-', ...
        'Color', color * 0.6, 'HandleVisibility', 'off');

    % 离群点
    if ~isempty(outliers)
        plot(x_center * ones(size(outliers)), outliers, 'o', ...
            'Color', color * 0.6, 'MarkerSize', 4, 'HandleVisibility', 'off');
    end
end
