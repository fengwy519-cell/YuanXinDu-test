function plot_scatter_cloud(all_frame_sets, test_cfg, output_dir, show_fig)
% plot_scatter_cloud  对选定的若干 z, 画 N_max 帧拟合中心 (u_c, v_c) 散点云.
%
%   plot_scatter_cloud(all_frame_sets, test_cfg, output_dir)
%
% 输入:
%   all_frame_sets   cell array, 每个元素是 frame_set
%   test_cfg         struct, 来自 config_test, 用到 .scatter_z_list_mm
%   output_dir       char, PNG 保存目录
%   show_fig         logical, 默认 false
%
% 显示:
%   - 子图数 = numel(test_cfg.scatter_z_list_mm), 横向排列
%   - 每个子图: N_max 帧 (u_c, v_c) 散点, 红十字标真中心
%     再叠加 σ_fit (算法自报) 椭圆 (中心 = 真中心, 半轴 = 单帧 σ 均值)
%     和 σ_repeat 椭圆 (中心 = 拟合中心均值, 半轴 = 帧间 std)
%   - 标题含 z 值与 PSF σ

    if nargin < 4, show_fig = false; end

    z_target_list = test_cfg.scatter_z_list_mm(:);
    n_target = numel(z_target_list);

    vis = 'off'; if show_fig, vis = 'on'; end
    fh = figure('Visible', vis, 'Position', [60, 60, 300*n_target + 60, 320]);

    theta = linspace(0, 2*pi, 120);

    for k = 1:n_target
        z_t = z_target_list(k);
        % 在 all_frame_sets 中找最接近 z_t 的 frame_set
        z_all = cellfun(@(fs) fs.z_mm, all_frame_sets);
        [~, iz] = min(abs(z_all - z_t));
        fs = all_frame_sets{iz};

        subplot(1, n_target, k);
        hold on; grid on; box on; axis equal;

        % 全部帧 (含 qc fail, fail 帧拟合中心可能是 NaN)
        u_arr = fs.u_c_fitted_pix;
        v_arr = fs.v_c_fitted_pix;
        qc    = fs.qc_pass_arr;

        % 通过的帧 (蓝点)
        plot(u_arr(qc), v_arr(qc), 'o', 'MarkerSize', 3, ...
            'MarkerEdgeColor', [0.1 0.4 0.8], 'MarkerFaceColor', [0.3 0.6 1.0], ...
            'DisplayName', 'qc pass');

        % 未通过的帧 (灰叉)
        if any(~qc)
            plot(u_arr(~qc), v_arr(~qc), 'x', 'MarkerSize', 6, ...
                'Color', [0.5 0.5 0.5], 'DisplayName', 'qc fail');
        end

        % 真中心红十字
        plot(fs.u_true_pix, fs.v_true_pix, 'r+', 'MarkerSize', 12, 'LineWidth', 2, ...
            'DisplayName', 'truth');

        % σ_fit 椭圆 (1-σ): 中心在真中心, 半轴 = mean(sigma_u/v)
        kept = qc & ~isnan(u_arr) & ~isnan(v_arr);
        if any(kept)
            sig_u_fit = sqrt(mean(fs.sigma_u_pix(kept).^2));
            sig_v_fit = sqrt(mean(fs.sigma_v_pix(kept).^2));
            plot(fs.u_true_pix + sig_u_fit*cos(theta), ...
                 fs.v_true_pix + sig_v_fit*sin(theta), ...
                 '-', 'Color', [0.9 0.3 0.3], 'LineWidth', 1.4, ...
                 'DisplayName', '\sigma_{fit} 1\sigma');

            % σ_repeat 椭圆: 中心在拟合中心均值, 半轴 = std
            uc_mean = mean(u_arr(kept));
            vc_mean = mean(v_arr(kept));
            if sum(kept) >= 2
                sig_u_rep = std(u_arr(kept));
                sig_v_rep = std(v_arr(kept));
                plot(uc_mean + sig_u_rep*cos(theta), ...
                     vc_mean + sig_v_rep*sin(theta), ...
                     '--', 'Color', [0.1 0.5 0.1], 'LineWidth', 1.4, ...
                     'DisplayName', '\sigma_{repeat} 1\sigma');
            end
        end

        xlabel('u_c (pix)'); ylabel('v_c (pix)');
        title(sprintf('z=%+.2f mm\n\\sigma_{PSF}=%.2f pix, N=%d', ...
            fs.z_mm, fs.psf_sigma_pix, fs.N_max), 'FontSize', 9);
        if k == 1
            legend('Location', 'best', 'FontSize', 7);
        end
    end

    sgtitle('Fitted-center scatter cloud (N = N_{max}) with \sigma ellipses', ...
        'FontSize', 11);

    save_path = fullfile(output_dir, 'fig_scatter_cloud.png');
    print(fh, save_path, '-dpng', '-r150');
    fprintf('  saved: %s\n', save_path);
    if ~show_fig, close(fh); end
end
