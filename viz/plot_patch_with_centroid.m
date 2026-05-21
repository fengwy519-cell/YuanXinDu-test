function plot_patch_with_centroid(I_DN, fit_result, cfg, title_str, save_path, show_fig)
% plot_patch_with_centroid  A2 patch 图叠加拟合质心和理论环位置.
%
%   plot_patch_with_centroid(I_DN, fit_result, cfg)
%   plot_patch_with_centroid(I_DN, fit_result, cfg, title_str)
%   plot_patch_with_centroid(I_DN, fit_result, cfg, title_str, save_path)
%
% 输入:
%   I_DN        uint16/double [N×N], 12-bit 仿真图像 (0-4095)
%   fit_result  fit_A2_center 返回的 result struct
%               (含 u_c_pix, v_c_pix, scale_pix_per_um,
%                   n_rings_detected, qc_pass, qc_reason)
%   cfg         shared config (含 A2_R_um, p_um_per_pix)
%   title_str   图标题附加字符串 (可选, 默认 '')
%   save_path   PNG 保存路径 (可选; 不传则不保存)

if nargin < 4 || isempty(title_str), title_str = ''; end
if nargin < 5, save_path  = ''; end
if nargin < 6, show_fig   = false; end

I = double(I_DN);

vis = 'off'; if show_fig, vis = 'on'; end
fig = figure('Visible', vis, 'Position', [100, 100, 680, 660]);
imagesc(I, [0, 4095]);
colormap(gray);
colorbar;
axis image;
hold on;

uc = fit_result.u_c_pix;
vc = fit_result.v_c_pix;

% 拟合质心: 红色十字
plot(uc, vc, 'r+', 'MarkerSize', 20, 'LineWidth', 2.5);
plot(uc, vc, 'ro', 'MarkerSize', 8,  'LineWidth', 1.5);

% 用拟合 scale 画各环理论圈
if isfield(fit_result, 'scale_pix_per_um') && ...
        ~isnan(fit_result.scale_pix_per_um) && fit_result.scale_pix_per_um > 0
    scale = fit_result.scale_pix_per_um;
else
    scale = 1.0 / cfg.p_um_per_pix;
end

ang = linspace(0, 2*pi, 360);
ring_rgb = [
    1.0  0.40 0.00;   % E1 橙
    1.0  0.75 0.00;   % E2 黄
    0.20 0.85 0.20;   % E3 绿
    0.00 0.75 1.00;   % E4 蓝
    0.80 0.20 1.00;   % E5 紫
    1.00 0.20 0.70;   % E6 粉
    1.00 0.30 0.30;   % E7 红
];
n_rings = numel(cfg.A2_R_um);
for k = 1:n_rings
    r_pix = cfg.A2_R_um(k) * scale;
    xc    = uc + r_pix * cos(ang);
    yc    = vc + r_pix * sin(ang);
    if k <= size(ring_rgb, 1)
        c = ring_rgb(k, :);
    else
        c = [1 1 1];
    end
    plot(xc, yc, '-', 'Color', c, 'LineWidth', 0.9);
end

xlabel('u (pix)');
ylabel('v (pix)');

qc_str = '';
if isfield(fit_result, 'qc_pass')
    if fit_result.qc_pass
        qc_str = '  [QC PASS]';
    else
        qc_str = '  [QC FAIL]';
    end
end
n_str = '';
if isfield(fit_result, 'n_rings_detected')
    n_str = sprintf('  n_rings=%d', fit_result.n_rings_detected);
end

line2 = sprintf('fitted center: u=%.3f  v=%.3f pix%s%s', uc, vc, n_str, qc_str);
if isempty(title_str)
    title(line2);
else
    title(sprintf('%s\n%s', title_str, line2));
end

hold off;

if ~isempty(save_path)
    par = fileparts(save_path);
    if ~isempty(par) && ~exist(par, 'dir')
        mkdir(par);
    end
    print(fig, save_path, '-dpng', '-r150');
    fprintf('  质心叠加图 -> %s\n', save_path);
end
if ~show_fig, close(fig); end
end
