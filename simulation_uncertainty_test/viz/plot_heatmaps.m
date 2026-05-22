function plot_heatmaps(stats_table, output_dir, show_fig)
% plot_heatmaps  z × N 二维热力图: RMS error / σ_repeat / QC 通过率.
%
%   plot_heatmaps(stats_table, output_dir)
%
% 输入:
%   stats_table   table, 来自 compute_statistics
%   output_dir    char, PNG 保存目录
%   show_fig      logical, 默认 false
%
% 显示 (一张 figure 内 6 个子图):
%   行 1: RMS error u / σ_repeat u / QC pass rate
%   行 2: RMS error v / σ_repeat v / Tier-2 trigger rate
%   每个子图: 行=z (从负到正), 列=N (从小到大), 色阶按指标
%   单元格内文字显示数值, 便于直接读数

    if nargin < 3, show_fig = false; end

    z_list = unique(stats_table.z_mm, 'sorted');
    N_list = unique(stats_table.N_frames, 'sorted');
    n_z = numel(z_list);
    n_N = numel(N_list);

    %% --- 构造 6 个矩阵 (n_z × n_N) ---
    M_rms_u    = NaN(n_z, n_N);
    M_rms_v    = NaN(n_z, n_N);
    M_sig_u    = NaN(n_z, n_N);
    M_sig_v    = NaN(n_z, n_N);
    M_qc       = NaN(n_z, n_N);
    M_tier2    = NaN(n_z, n_N);

    for iz = 1:n_z
        for iN = 1:n_N
            mask = (stats_table.z_mm == z_list(iz)) & ...
                   (stats_table.N_frames == N_list(iN));
            if any(mask)
                row = stats_table(mask, :);
                M_rms_u(iz, iN) = row.rms_error_u_pix(1);
                M_rms_v(iz, iN) = row.rms_error_v_pix(1);
                M_sig_u(iz, iN) = row.sigma_repeat_u_pix(1);
                M_sig_v(iz, iN) = row.sigma_repeat_v_pix(1);
                M_qc(iz, iN)    = row.qc_pass_rate(1);
                M_tier2(iz, iN) = row.tier2_trigger_rate(1);
            end
        end
    end

    vis = 'off'; if show_fig, vis = 'on'; end
    fh = figure('Visible', vis, 'Position', [80, 80, 1200, 800]);

    panels = { ...
        M_rms_u, 'RMS error u (pix)', 'parula'; ...
        M_sig_u, '\sigma_{repeat} u (pix)', 'parula'; ...
        M_qc,    'QC pass rate', 'summer'; ...
        M_rms_v, 'RMS error v (pix)', 'parula'; ...
        M_sig_v, '\sigma_{repeat} v (pix)', 'parula'; ...
        M_tier2, 'Tier-2 trigger rate', 'autumn' ...
    };

    for p = 1:6
        subplot(2, 3, p);
        M = panels{p, 1};
        imagesc(M);
        colormap(gca, panels{p, 3});
        colorbar;
        set(gca, 'XTick', 1:n_N, 'XTickLabel', arrayfun(@(x) sprintf('%d', x), N_list, ...
            'UniformOutput', false));
        set(gca, 'YTick', 1:n_z, 'YTickLabel', arrayfun(@(x) sprintf('%+.2f', x), z_list, ...
            'UniformOutput', false));
        xlabel('N frames');
        ylabel('z (mm)');
        title(panels{p, 2}, 'Interpreter', 'tex');
        axis tight;

        % 单元格内标数值 (便于截图汇报)
        for iz = 1:n_z
            for iN = 1:n_N
                v = M(iz, iN);
                if isnan(v), continue; end
                if p == 3 || p == 6
                    txt = sprintf('%.2f', v);     % 比率类
                else
                    txt = sprintf('%.4f', v);     % 误差类
                end
                text(iN, iz, txt, 'HorizontalAlignment', 'center', ...
                    'FontSize', 7, 'Color', 'k');
            end
        end
    end

    sgtitle('Heatmaps: error / \sigma / QC / Tier-2 over (z, N)', 'FontSize', 11);

    save_path = fullfile(output_dir, 'fig_heatmaps.png');
    print(fh, save_path, '-dpng', '-r150');
    fprintf('  saved: %s\n', save_path);
    if ~show_fig, close(fh); end
end
