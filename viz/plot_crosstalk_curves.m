function plot_crosstalk_curves(res, output_dir)
% plot_crosstalk_curves - 绘制单对串扰扫描结果: bias 与 du/dv vs z
%
% 输入:
%   res         run_pair_crosstalk 输出
%   output_dir  写图目录, 保存为 ct_<target>_with_<neighbor>.png

    fig = figure('Visible', 'off', 'Position', [100, 100, 900, 360]);

    % (左) bias vs z
    subplot(1, 2, 1);
    semilogy(res.z_mm_list, max(res.bias_pix, 1e-4), 'o-', 'LineWidth', 1.2); hold on;
    yline(res.threshold_pix, 'r--', 'LineWidth', 1.2, ...
          'Label', sprintf('threshold = %.3g pix', res.threshold_pix));
    xlabel('z (mm)');
    ylabel('bias = max(|Δu|,|Δv|)  (pix, log)');
    title_str = sprintf('%s with %s neighbor', res.target_name, res.neighbor_name);
    if isfinite(res.z_crosstalk_mm)
        title_str = sprintf('%s\nz\\_crosstalk = %.2f mm', title_str, res.z_crosstalk_mm);
    else
        title_str = sprintf('%s\nno crosstalk in scan range', title_str);
    end
    title(title_str);
    grid on;

    % (右) du / dv 分量
    subplot(1, 2, 2);
    plot(res.z_mm_list, res.du_pix, 'o-', 'DisplayName', '\Delta u'); hold on;
    plot(res.z_mm_list, res.dv_pix, 's-', 'DisplayName', '\Delta v');
    yline(+res.threshold_pix, 'r--');
    yline(-res.threshold_pix, 'r--');
    xlabel('z (mm)');
    ylabel('centroid shift (pix)');
    title(sprintf('neighbor offset = (%.0f, %.0f) μm', ...
          res.neighbor_du_um, res.neighbor_dv_um));
    legend('Location', 'best');
    grid on;

    fname = sprintf('ct_%s_with_%s.png', res.target_name, res.neighbor_name);
    saveas(fig, fullfile(output_dir, fname));
    close(fig);
end
