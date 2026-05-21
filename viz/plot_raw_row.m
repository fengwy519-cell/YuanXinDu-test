function plot_raw_row(patches, z_labels, save_path, show_fig)
% plot_raw_row  将多帧原始 A2 图像排成一行显示在单一 figure 中.
%
%   plot_raw_row(patches, z_labels)
%   plot_raw_row(patches, z_labels, save_path)
%   plot_raw_row(patches, z_labels, save_path, true)   % 弹窗
%
% 输入:
%   patches   cell array {n x 1}, 每个元素为 uint16/double [N×N] 12-bit 图像
%   z_labels  cell array {n x 1}, 各图标签字符串 (如 'z=+0.0mm')
%   save_path char, PNG 保存路径 (可选)
%   show_fig  logical, true=弹窗保留 figure (默认 false)
%
% 注: 保存的 PNG 为屏幕分辨率 (颜色映射后的 8-bit RGB 截图), 非原始 DN 数据.
%     原始 16-bit 单帧请用 save_raw_image() 逐帧保存.

if nargin < 3, save_path = ''; end
if nargin < 4, show_fig  = false; end

n   = numel(patches);
vis = 'off'; if show_fig, vis = 'on'; end

W_per = 250;
H_fig = 290;
fig = figure('Visible', vis, 'Position', [30, 500, n * W_per + 60, H_fig], ...
    'Color', 'white', 'Name', 'Raw synthetic images (12-bit, frame 1 per z)');

for i = 1:n
    ax = subplot(1, n, i);
    imagesc(ax, double(patches{i}), [0, 4095]);
    colormap(ax, gray);
    axis(ax, 'image', 'off');
    if i <= numel(z_labels)
        title(ax, z_labels{i}, 'FontSize', 7, 'Interpreter', 'none');
    end
end

sgtitle('Raw synthetic images  (frame 1, 12-bit DNs, gray LUT [0-4095])', ...
    'FontSize', 9);

if ~isempty(save_path)
    par = fileparts(save_path);
    if ~isempty(par) && ~exist(par, 'dir'), mkdir(par); end
    print(fig, save_path, '-dpng', '-r120');
    fprintf('  原始图行  -> %s\n', save_path);
end
if ~show_fig, close(fig); end
end
