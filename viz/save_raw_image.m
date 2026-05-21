function save_raw_image(I_DN, save_path, show_fig)
% save_raw_image  保存 / 显示原始仿真图像 (无坐标轴、无标题、无颜色条).
%
%   save_raw_image(I_DN, save_path)
%   save_raw_image(I_DN, save_path, true)   % 同时弹窗显示
%
% 输入:
%   I_DN      uint16/double [N×N], 12-bit 图像 (0-4095)
%   save_path char, PNG 保存路径 (空则不保存)
%   show_fig  logical, true=弹窗并保留 figure (默认 false)
%
% 保存格式: 8-bit 灰度 PNG (12-bit 线性映射到 0-255), 无任何 MATLAB 装饰.
% 等效于相机实拍图导出.

if nargin < 2, save_path = ''; end
if nargin < 3, show_fig  = false; end

I_8bit = uint8(round(double(I_DN) / 4095 * 255));

if ~isempty(save_path)
    par = fileparts(save_path);
    if ~isempty(par) && ~exist(par, 'dir'), mkdir(par); end
    imwrite(I_8bit, save_path, 'png');
    fprintf('  原始图像  -> %s\n', save_path);
end

if show_fig
    fig = figure('Visible', 'on', ...
        'Position', [50, 50, 600, 600], ...
        'Color', 'black', ...
        'Name', save_path);
    ah = axes('Parent', fig, 'Position', [0 0 1 1], 'Units', 'normalized');
    imagesc(ah, double(I_DN), [0, 4095]);
    colormap(ah, gray);
    axis(ah, 'image', 'off');
end
end
