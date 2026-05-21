function plot_annot_row(patches, fit_results, cfg, z_labels, save_path, show_fig)
% plot_annot_row  将多帧 A2 标注图(质心+理论环)排成一行显示在单一 figure 中.
%
%   plot_annot_row(patches, fit_results, cfg, z_labels)
%   plot_annot_row(patches, fit_results, cfg, z_labels, save_path)
%   plot_annot_row(patches, fit_results, cfg, z_labels, save_path, true)
%
% 输入:
%   patches     cell array {n}, uint16/double [N×N] 仿真图像
%   fit_results cell array {n}, fit_A2_center result struct
%   cfg         shared config (含 A2_R_um, p_um_per_pix)
%   z_labels    cell array {n}, 标签字符串
%   save_path   PNG 保存路径 (可选)
%   show_fig    logical, 是否弹窗 (默认 false)
%
% 每幅子图内容:
%   - 灰度底图 (DN 域 [0 4095])
%   - 七圈理论环 (按拟合 scale) + 质心红十字
%   - 标题: z 标签 + QC 状态 + u,v 坐标

if nargin < 5, save_path = ''; end
if nargin < 6, show_fig  = false; end

n   = numel(patches);
vis = 'off'; if show_fig, vis = 'on'; end

ring_rgb = [
    1.0  0.40 0.00;   % E1 橙
    1.0  0.75 0.00;   % E2 黄
    0.20 0.85 0.20;   % E3 绿
    0.00 0.75 1.00;   % E4 蓝
    0.80 0.20 1.00;   % E5 紫
    1.00 0.20 0.70;   % E6 粉
    1.00 0.30 0.30;   % E7 红
];
ang = linspace(0, 2*pi, 180);

W_per = 260;
H_fig = 300;
fig = figure('Visible', vis, 'Position', [30, 150, n * W_per + 60, H_fig], ...
    'Color', 'white', 'Name', 'Annotated images: centroid + ring fit (frame 1 per z)');

for i = 1:n
    ax = subplot(1, n, i);
    I  = double(patches{i});
    fr = fit_results{i};

    imagesc(ax, I, [0, 4095]);
    colormap(ax, gray);
    axis(ax, 'image', 'off');
    hold(ax, 'on');

    uc = fr.u_c_pix;
    vc = fr.v_c_pix;

    % 质心标记
    plot(ax, uc, vc, 'r+', 'MarkerSize', 14, 'LineWidth', 2.0);
    plot(ax, uc, vc, 'ro', 'MarkerSize', 5,  'LineWidth', 1.2);

    % 理论环 (用拟合 scale)
    if isfield(fr, 'scale_pix_per_um') && ...
            ~isnan(fr.scale_pix_per_um) && fr.scale_pix_per_um > 0
        scale = fr.scale_pix_per_um;
    else
        scale = 1.0 / cfg.p_um_per_pix;
    end
    n_rings = min(numel(cfg.A2_R_um), size(ring_rgb, 1));
    for k = 1:n_rings
        r = cfg.A2_R_um(k) * scale;
        plot(ax, uc + r * cos(ang), vc + r * sin(ang), '-', ...
            'Color', ring_rgb(k, :), 'LineWidth', 0.7);
    end

    hold(ax, 'off');

    % 子图标题
    qc_tag = 'P'; if ~fr.qc_pass, qc_tag = 'F'; end
    lbl = '';
    if i <= numel(z_labels), lbl = z_labels{i}; end
    title(ax, sprintf('%s [%s]\nu=%.2f v=%.2f', ...
        lbl, qc_tag, uc, vc), 'FontSize', 6.5, 'Interpreter', 'none');
end

sgtitle('Annotated images: centroid (red) + ring fit  (frame 1)', 'FontSize', 9);

if ~isempty(save_path)
    par = fileparts(save_path);
    if ~isempty(par) && ~exist(par, 'dir'), mkdir(par); end
    print(fig, save_path, '-dpng', '-r120');
    fprintf('  标注图行  -> %s\n', save_path);
end
if ~show_fig, close(fig); end
end
