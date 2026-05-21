function plot_centroid_trajectory(all_zres, save_path, show_fig)
% plot_centroid_trajectory  在 u-v 平面绘制各 z 点质心轨迹 (配色按 z 值).
%
%   plot_centroid_trajectory(all_zres)
%   plot_centroid_trajectory(all_zres, save_path)
%   plot_centroid_trajectory(all_zres, save_path, true)   % 弹窗
%
% 输入:
%   all_zres   struct array, 来自 per_zpoint (需含 z_nominal_mm 字段,
%              由 demo 在 per_zpoint 调用后手动附加)
%   save_path  PNG 保存路径 (可选)
%   show_fig   logical, 是否弹窗 (默认 false)
%
% 显示:
%   - u_mean / v_mean 散点, 配色从蓝 (z 最小) → 红 (z 最大)
%   - QC pass: 实心圆; QC fail: 叉号
%   - 连线展示轨迹走向
%   - 各点旁标注 z 值

if nargin < 2, save_path = ''; end
if nargin < 3, show_fig  = false; end

vis = 'off'; if show_fig, vis = 'on'; end

n_z = numel(all_zres);
u_vals  = zeros(n_z, 1);
v_vals  = zeros(n_z, 1);
z_vals  = zeros(n_z, 1);
qc_ok   = false(n_z, 1);

for i = 1:n_z
    u_vals(i) = all_zres(i).u_mean_pix;
    v_vals(i) = all_zres(i).v_mean_pix;
    z_vals(i) = all_zres(i).z_nominal_mm;
    qc_ok(i)  = all_zres(i).qc_pass;
end

% 配色: 冷色(蓝) → 暖色(红)
cmap = jet(n_z);

fig = figure('Visible', vis, 'Position', [200, 200, 660, 600]);
hold on;

% 连线 (细灰线)
plot(u_vals, v_vals, '-', 'Color', [0.6 0.6 0.6], 'LineWidth', 0.8, ...
    'HandleVisibility', 'off');

% 各 z 点散点
for i = 1:n_z
    c = cmap(i, :);
    lbl = sprintf('z=%+.1f mm', z_vals(i));
    if qc_ok(i)
        plot(u_vals(i), v_vals(i), 'o', 'Color', c, ...
            'MarkerFaceColor', c, 'MarkerSize', 10, 'DisplayName', lbl);
    else
        plot(u_vals(i), v_vals(i), 'x', 'Color', c, ...
            'MarkerSize', 12, 'LineWidth', 2.0, ...
            'DisplayName', [lbl ' (qc_fail)']);
    end
    text(u_vals(i) + 0.02, v_vals(i), sprintf(' %+.1f', z_vals(i)), ...
        'Color', c, 'FontSize', 8, 'HandleVisibility', 'off');
end

% 轴范围留白
u_rng = max(u_vals) - min(u_vals);
v_rng = max(v_vals) - min(v_vals);
pad   = max(0.5, 0.25 * max(u_rng, v_rng));
xlim([min(u_vals) - pad, max(u_vals) + pad]);
ylim([min(v_vals) - pad, max(v_vals) + pad]);

axis equal;
grid on;
box on;
xlabel('u mean (pix)');
ylabel('v mean (pix)');
title('Centroid trajectory in u-v plane (colored by z)');
legend('Location', 'best', 'FontSize', 8);
hold off;

if ~isempty(save_path)
    par = fileparts(save_path);
    if ~isempty(par) && ~exist(par, 'dir'), mkdir(par); end
    print(fig, save_path, '-dpng', '-r150');
    fprintf('  质心轨迹图 -> %s\n', save_path);
end
if ~show_fig, close(fig); end
end
