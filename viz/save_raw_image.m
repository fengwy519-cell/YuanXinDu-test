function save_raw_image(I_DN, save_path)
% save_raw_image  将仿真图像保存为 16-bit 灰度 PNG (无坐标轴/标题/颜色条).
%
%   save_raw_image(I_DN, save_path)
%
% 输入:
%   I_DN      uint16/double [N×N], 12-bit 图像 (值域 0-4095)
%   save_path char, PNG 保存路径 (含父目录, 自动 mkdir)
%
% 输出格式: 16-bit 灰度 PNG (uint16, 值域保持 0-4095).
% 等效于相机原始采集图导出, 可直接用 ImageJ / MATLAB imshow 以原始 DN 读取.
%
% 显示说明: 本函数仅做文件保存. 弹窗展示请使用 plot_raw_row().

if nargin < 2, save_path = ''; end

if ~isempty(save_path)
    par = fileparts(save_path);
    if ~isempty(par) && ~exist(par, 'dir'), mkdir(par); end
    imwrite(uint16(round(double(I_DN))), save_path, 'png');
    fprintf('  原始图像(16-bit) -> %s\n', save_path);
end
end
