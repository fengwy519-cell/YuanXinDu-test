function plot_uz_vz_fit(fres, save_path, show_fig)
% plot_uz_vz_fit  绘制 u(z), v(z) 数据与 WLS 拟合直线
%
% 用法:
%   plot_uz_vz_fit(fres);              % 屏幕显示
%   plot_uz_vz_fit(fres, 'out.png');    % 保存到文件
%
% 输入:
%   fres       来自 per_feature_round 的 struct
%   save_path  (可选) char, 保存路径; 含父目录会自动 mkdir
%
% 设计:
%   - 上面板: u_mean (pix) vs z (mm) + 拟合直线 + 残差注释
%   - 下面板: v_mean (pix) vs z (mm) + 拟合直线 + 残差注释
%   - 子标题含 theta_x/y_raw_mrad, k_x/y, RMS
%   - figure 标题含 mode / round / feature

if nargin < 2, save_path = ''; end
if nargin < 3, show_fig  = false; end
if ~fres.qc_pass && isempty(fres.z_used_mm)
    warning('plot_uz_vz_fit:no_data', 'fres has no usable data, skipping');
    return;
end

z_mm    = fres.z_used_mm(:);
u_mean  = fres.u_mean_used_pix(:);
v_mean  = fres.v_mean_used_pix(:);
u_fit   = fres.u_fitted_pix(:);
v_fit   = fres.v_fitted_pix(:);

vis = 'off'; if show_fig, vis = 'on'; end
fh = figure('Visible', vis, 'Position', [100, 100, 800, 700]);

% --- u(z) ---
subplot(2, 1, 1);
hold on;
plot(z_mm, u_mean, 'bo', 'MarkerFaceColor', 'b', 'DisplayName', 'u\_mean');
% 拟合直线用更密 z
zline = linspace(min(z_mm), max(z_mm), 100)';
% 重构 beta0_u = mean(u_fit) - k_x * mean(z) 简化, 但 u_fit 已对应 z_mm 网格
% 直接画拟合的 (z, u_fit) 用插值
plot(zline, interp1(z_mm, u_fit, zline, 'linear', 'extrap'), 'r-', 'LineWidth', 1.5, ...
    'DisplayName', sprintf('WLS fit, k_x=%.4g pix/mm', fres.k_x_pix_per_mm));
grid on;
xlabel('z (mm)');
ylabel('u\_mean (pix)');
title(sprintf('u(z) fit, \\theta_x=%.4g mrad, RMS=%.4g pix', ...
    fres.theta_x_raw_mrad, fres.rms_resid_u_pix));
legend('Location', 'best');

% --- v(z) ---
subplot(2, 1, 2);
hold on;
plot(z_mm, v_mean, 'gs', 'MarkerFaceColor', 'g', 'DisplayName', 'v\_mean');
plot(zline, interp1(z_mm, v_fit, zline, 'linear', 'extrap'), 'r-', 'LineWidth', 1.5, ...
    'DisplayName', sprintf('WLS fit, k_y=%.4g pix/mm', fres.k_y_pix_per_mm));
grid on;
xlabel('z (mm)');
ylabel('v\_mean (pix)');
title(sprintf('v(z) fit, \\theta_y=%.4g mrad, RMS=%.4g pix', ...
    fres.theta_y_raw_mrad, fres.rms_resid_v_pix));
legend('Location', 'best');

% --- figure 标题 ---
sgtitle(sprintf('zone=%s, feature=%d, round=%d, mode=%s, qc=%s', ...
    fres.zone_id_str, fres.feature_id, fres.round_id, ...
    fres.test_mode_str, fres.qc_reason));

if ~isempty(save_path)
    [pdir, ~, ~] = fileparts(save_path);
    if ~isempty(pdir) && ~exist(pdir, 'dir')
        mkdir(pdir);
    end
    print(fh, save_path, '-dpng', '-r150');
end
if ~show_fig, close(fh); end

end
