function plot_edge_detection(I_DN, edges, fit_result, cfg, title_str, save_path, show_fig)
% plot_edge_detection  在 A2 patch 上叠加检测到的边缘点 (按环上色).
%
%   plot_edge_detection(I_DN, edges, fit_result, cfg)
%   plot_edge_detection(I_DN, edges, fit_result, cfg, title_str, save_path, show_fig)
%
% 输入:
%   I_DN       uint16/double [N×N], 12-bit 图像
%   edges      fit_A2_center 返回的 result.diagnostics.edges (struct array)
%   fit_result fit_A2_center 返回的 result struct
%   cfg        shared config (含 A2_R_um, p_um_per_pix)
%   title_str  附加标题字符串 (可选)
%   save_path  PNG 保存路径 (可选)
%   show_fig   logical, 是否弹窗 (默认 false)
%
% 显示内容:
%   - 灰度底图 (imagesc, [0 4095])
%   - 按 E1~E7 染色的边缘点 (小圆点)
%   - 白色 "+" 标记拟合质心
%   - 图例注明各环点数 + paired/unresolved 状态

if nargin < 5 || isempty(title_str), title_str = ''; end
if nargin < 6, save_path = ''; end
if nargin < 7, show_fig  = false; end

vis = 'off'; if show_fig, vis = 'on'; end

I = double(I_DN);
fig = figure('Visible', vis, 'Position', [150, 150, 720, 700]);
imagesc(I, [0, 4095]);
colormap(gray);
axis image;
hold on;

ring_rgb = [
    1.00  0.40  0.00;  % E1 orange
    1.00  0.75  0.00;  % E2 yellow
    0.20  0.85  0.20;  % E3 green
    0.00  0.75  1.00;  % E4 cyan
    0.80  0.20  1.00;  % E5 purple
    1.00  0.20  0.70;  % E6 pink
    1.00  0.30  0.30;  % E7 red
];

if ~isempty(edges)
    for eid = 1:7
        mask = ([edges.edge_idx] == eid);
        if ~any(mask), continue; end
        u_pts = [edges(mask).u_pix];
        v_pts = [edges(mask).v_pix];
        c = ring_rgb(eid, :);
        % paired 状态: 检查第一个点的 paired_status_str
        pstat = edges(find(mask, 1)).paired_status_str;
        lbl = sprintf('E%d (%d pts, %s)', eid, sum(mask), pstat);
        plot(u_pts, v_pts, '.', 'Color', c, 'MarkerSize', 3, 'DisplayName', lbl);
    end
end

% 拟合质心: 白色十字
uc = fit_result.u_c_pix;
vc = fit_result.v_c_pix;
plot(uc, vc, 'w+', 'MarkerSize', 20, 'LineWidth', 2.5, 'DisplayName', ...
    sprintf('centroid (%.3f, %.3f)', uc, vc));

xlabel('u (pix)');
ylabel('v (pix)');

qc_str = '';
if isfield(fit_result, 'qc_pass')
    if fit_result.qc_pass, qc_str = '[QC PASS]'; else, qc_str = '[QC FAIL]'; end
end
sub_title = sprintf('n_edge_pts=%d  n_rings=%d  n_unres=%d  %s', ...
    numel(edges), fit_result.n_rings_detected, ...
    fit_result.n_rings_paired_unresolved, qc_str);

if isempty(title_str)
    title(sub_title);
else
    title(sprintf('%s\n%s', title_str, sub_title));
end

legend('Location', 'southeast', 'FontSize', 7, 'Color', [0.15 0.15 0.15], ...
    'TextColor', 'white');

hold off;

if ~isempty(save_path)
    par = fileparts(save_path);
    if ~isempty(par) && ~exist(par, 'dir'), mkdir(par); end
    print(fig, save_path, '-dpng', '-r150');
    fprintf('  边缘检测图 -> %s\n', save_path);
end
if ~show_fig, close(fig); end
end
