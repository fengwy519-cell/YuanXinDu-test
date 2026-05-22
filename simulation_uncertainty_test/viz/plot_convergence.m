function plot_convergence(stats_table, output_dir, show_fig)
% plot_convergence  σ_mean vs 1/sqrt(N) 收敛曲线: 验证中心极限定理预期.
%
%   plot_convergence(stats_table, output_dir)
%
% 输入:
%   stats_table   table, 来自 compute_statistics
%   output_dir    char, PNG 保存目录
%   show_fig      logical, 默认 false
%
% 显示:
%   - 上面板 u 方向: 对每个 z, 画 σ_mean_u_pix 随 1/sqrt(N) 变化的散点
%     不同 z 用不同颜色, 同色添加一条 σ_mean = σ_repeat(N_max) / sqrt(N)
%     的理论参考线 (虚线)
%   - 下面板 v 方向: 同上
%
% 物理意义:
%   独立同分布样本下, 均值的标准差 ∝ 1/sqrt(N). 该图验证仿真侧的帧间独立性
%   (跨帧 seed 独立 → 实际曲线应非常接近理论虚线; 若偏离, 说明数据被 PSF
%   或某种系统相关性"污染").

    if nargin < 3, show_fig = false; end

    z_list = unique(stats_table.z_mm, 'sorted');
    N_list = unique(stats_table.N_frames, 'sorted');
    n_z    = numel(z_list);

    x = 1 ./ sqrt(N_list);

    cmap = jet(n_z);

    vis = 'off'; if show_fig, vis = 'on'; end
    fh = figure('Visible', vis, 'Position', [100, 100, 900, 700]);

    for iax = 1:2
        subplot(2, 1, iax);
        hold on; grid on; box on;

        for iz = 1:n_z
            z = z_list(iz);
            T_z = stats_table(stats_table.z_mm == z, :);
            [~, sort_idx] = sort(T_z.N_frames);

            if iax == 1
                y = T_z.sigma_mean_u_pix(sort_idx);
            else
                y = T_z.sigma_mean_v_pix(sort_idx);
            end

            % 实测: 散点 + 连线
            plot(x, y, '-o', 'Color', cmap(iz, :), 'MarkerFaceColor', cmap(iz, :), ...
                'LineWidth', 1.2, 'MarkerSize', 5, ...
                'DisplayName', sprintf('z=%+.1f', z));

            % 理论虚线: σ_mean = σ_repeat(N_max) / sqrt(N)
            % 等价于在 1/sqrt(N) 域内是一条过原点的直线
            if iax == 1
                sig_rep_Nmax = T_z.sigma_repeat_u_pix(T_z.N_frames == max(N_list));
            else
                sig_rep_Nmax = T_z.sigma_repeat_v_pix(T_z.N_frames == max(N_list));
            end
            if ~isempty(sig_rep_Nmax) && ~isnan(sig_rep_Nmax)
                plot(x, sig_rep_Nmax * x, ':', 'Color', cmap(iz, :), ...
                    'LineWidth', 1.0, 'HandleVisibility', 'off');
            end
        end

        xlabel('1 / \surd N');
        if iax == 1
            ylabel('\sigma_{mean} u (pix)');
            title('U direction: \sigma_{mean} vs 1/\surd N (dashed = ideal scaling)');
        else
            ylabel('\sigma_{mean} v (pix)');
            title('V direction: \sigma_{mean} vs 1/\surd N (dashed = ideal scaling)');
        end
        legend('Location', 'best', 'FontSize', 7, 'NumColumns', 2);
    end

    sgtitle('Mean-\sigma convergence with frame count', 'FontSize', 11);

    save_path = fullfile(output_dir, 'fig_convergence.png');
    print(fh, save_path, '-dpng', '-r150');
    fprintf('  saved: %s\n', save_path);
    if ~show_fig, close(fh); end
end
