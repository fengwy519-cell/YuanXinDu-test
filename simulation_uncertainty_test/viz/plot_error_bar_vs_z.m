function plot_error_bar_vs_z(stats_table, output_dir, show_fig)
% plot_error_bar_vs_z  误差棒图: RMS error vs z, 每个 N 一条线.
%
%   plot_error_bar_vs_z(stats_table, output_dir)
%   plot_error_bar_vs_z(stats_table, output_dir, true)
%
% 输入:
%   stats_table   table, 来自 compute_statistics
%   output_dir    char, PNG 保存目录
%   show_fig      logical, 是否弹窗 (默认 false)
%
% 显示:
%   - 上面板 u 方向: x=z_mm, y=rms_error_u_pix, 不同 N 用不同颜色线条
%     误差棒上下沿 = max_abs_err (展示分布最坏情况)
%   - 下面板 v 方向: 同上
%   - 标记 σ_PSF 量级在副坐标

    if nargin < 3, show_fig = false; end

    N_list = unique(stats_table.N_frames, 'sorted');
    n_N    = numel(N_list);
    z_list = unique(stats_table.z_mm, 'sorted');

    cmap = lines(n_N);

    vis = 'off'; if show_fig, vis = 'on'; end
    fh = figure('Visible', vis, 'Position', [100, 100, 900, 700]);

    for iax = 1:2
        subplot(2, 1, iax);
        hold on; grid on; box on;
        for iN = 1:n_N
            N = N_list(iN);
            T_N = stats_table(stats_table.N_frames == N, :);
            [zs, sort_idx] = sort(T_N.z_mm);
            if iax == 1
                ys = T_N.rms_error_u_pix(sort_idx);
                upper = T_N.max_abs_err_u_pix(sort_idx) - ys;   % 上沿 = max - rms
            else
                ys = T_N.rms_error_v_pix(sort_idx);
                upper = T_N.max_abs_err_v_pix(sort_idx) - ys;
            end
            % 用 errorbar: 下沿 = 0 (rms 是非负), 上沿 = max - rms
            errorbar(zs, ys, zeros(size(ys)), upper, '-o', ...
                'Color', cmap(iN, :), 'MarkerFaceColor', cmap(iN, :), ...
                'LineWidth', 1.4, 'MarkerSize', 6, ...
                'DisplayName', sprintf('N=%d', N));
        end
        xlabel('z_{defocus} (mm)');
        if iax == 1
            ylabel('RMS error u (pix)');
            title('U direction: RMS error vs z (bars = max abs err)');
        else
            ylabel('RMS error v (pix)');
            title('V direction: RMS error vs z (bars = max abs err)');
        end
        % 标线: V0/V1/V2/V3 精度目标
        yline(0.005, ':',  'V0 (0.005)', 'Color', [0.4 0.4 0.4]);
        yline(0.02,  ':',  'V1 (0.02)',  'Color', [0.4 0.4 0.4]);
        yline(0.03,  ':',  'V2 (0.03)',  'Color', [0.4 0.4 0.4]);
        yline(0.10,  ':',  'V3 (0.10)',  'Color', [0.4 0.4 0.4]);
        legend('Location', 'best', 'FontSize', 8);
        set(gca, 'YScale', 'log');   % log 标尺看跨数量级更清楚
        xlim([min(z_list) - 0.1, max(z_list) + 0.1]);
    end

    sgtitle('Fitting RMS error vs defocus (per N frames)', 'FontSize', 11);

    save_path = fullfile(output_dir, 'fig_error_bar_vs_z.png');
    print(fh, save_path, '-dpng', '-r150');
    fprintf('  saved: %s\n', save_path);
    if ~show_fig, close(fh); end
end
