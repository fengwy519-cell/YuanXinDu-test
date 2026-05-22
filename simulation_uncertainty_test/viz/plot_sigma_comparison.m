function plot_sigma_comparison(stats_table, output_dir, show_fig)
% plot_sigma_comparison  对比算法自报 σ_fit 与实际帧间散布 σ_repeat 随 z 的变化.
%
%   plot_sigma_comparison(stats_table, output_dir)
%
% 输入:
%   stats_table   table, 来自 compute_statistics
%   output_dir    char, PNG 保存目录
%   show_fig      logical, 默认 false
%
% 显示:
%   - 2 × n_N 子图: 第一行 u 方向, 第二行 v 方向; 每列对应一个 N
%   - 每个子图: σ_fit (实线) + σ_repeat (虚线) vs z
%   - 若 σ_fit < σ_repeat 大幅, 提示算法 σ 低估真实散布
%   - 若 σ_fit > σ_repeat 大幅, 提示算法 σ 偏保守

    if nargin < 3, show_fig = false; end

    N_list = unique(stats_table.N_frames, 'sorted');
    n_N    = numel(N_list);

    vis = 'off'; if show_fig, vis = 'on'; end
    fh = figure('Visible', vis, 'Position', [100, 100, 280*n_N + 80, 600]);

    for iN = 1:n_N
        N = N_list(iN);
        T_N = stats_table(stats_table.N_frames == N, :);
        [zs, sort_idx] = sort(T_N.z_mm);

        sig_fit_u    = T_N.sigma_fit_u_pix(sort_idx);
        sig_rep_u    = T_N.sigma_repeat_u_pix(sort_idx);
        sig_fit_v    = T_N.sigma_fit_v_pix(sort_idx);
        sig_rep_v    = T_N.sigma_repeat_v_pix(sort_idx);

        % u 行
        subplot(2, n_N, iN);
        semilogy(zs, sig_fit_u, '-o', 'LineWidth', 1.4, 'MarkerFaceColor', 'auto', ...
            'DisplayName', '\sigma_{fit} (algo)');
        hold on;
        semilogy(zs, sig_rep_u, '--s', 'LineWidth', 1.4, 'MarkerFaceColor', 'auto', ...
            'DisplayName', '\sigma_{repeat} (obs)');
        grid on; box on;
        xlabel('z_{defocus} (mm)');
        ylabel('\sigma (pix), u');
        title(sprintf('U  N=%d', N));
        legend('Location', 'best', 'FontSize', 8);

        % v 行
        subplot(2, n_N, n_N + iN);
        semilogy(zs, sig_fit_v, '-o', 'LineWidth', 1.4, 'MarkerFaceColor', 'auto', ...
            'DisplayName', '\sigma_{fit} (algo)');
        hold on;
        semilogy(zs, sig_rep_v, '--s', 'LineWidth', 1.4, 'MarkerFaceColor', 'auto', ...
            'DisplayName', '\sigma_{repeat} (obs)');
        grid on; box on;
        xlabel('z_{defocus} (mm)');
        ylabel('\sigma (pix), v');
        title(sprintf('V  N=%d', N));
        legend('Location', 'best', 'FontSize', 8);
    end

    sgtitle('\sigma_{fit} (algorithm self-reported) vs \sigma_{repeat} (frame-to-frame)', ...
        'FontSize', 11);

    save_path = fullfile(output_dir, 'fig_sigma_comparison.png');
    print(fh, save_path, '-dpng', '-r150');
    fprintf('  saved: %s\n', save_path);
    if ~show_fig, close(fh); end
end
