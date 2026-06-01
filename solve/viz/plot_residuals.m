function plot_residuals(fres, save_path, show_fig)
% plot_residuals  绘制 u/v 残差 vs z
%
% 用法:
%   plot_residuals(fres);
%   plot_residuals(fres, 'resid.png');
%
% 输入:
%   fres        来自 per_feature_round
%   save_path   (可选) char

if nargin < 2, save_path = ''; end
if nargin < 3, show_fig  = false; end
if isempty(fres.z_used_mm)
    warning('plot_residuals:no_data', 'fres has no usable data, skipping');
    return;
end

z_mm  = fres.z_used_mm(:);
ru    = fres.resid_u_pix(:);
rv    = fres.resid_v_pix(:);

vis = 'off'; if show_fig, vis = 'on'; end
fh = figure('Visible', vis, 'Position', [100, 100, 800, 500]);

subplot(2, 1, 1);
stem(z_mm, ru, 'b', 'filled');
hold on;
yline(0, 'k--');
grid on;
xlabel('z (mm)');
ylabel('u resid (pix)');
title(sprintf('u residuals, RMS=%.4g, max=%.4g, chi2_red=%.3g', ...
    fres.rms_resid_u_pix, fres.max_abs_resid_u_pix, fres.chi2_red_u));

subplot(2, 1, 2);
stem(z_mm, rv, 'g', 'filled');
hold on;
yline(0, 'k--');
grid on;
xlabel('z (mm)');
ylabel('v resid (pix)');
title(sprintf('v residuals, RMS=%.4g, max=%.4g, chi2_red=%.3g', ...
    fres.rms_resid_v_pix, fres.max_abs_resid_v_pix, fres.chi2_red_v));

sgtitle(sprintf('Residuals: zone=%s, feature=%d, round=%d, mode=%s', ...
    fres.zone_id_str, fres.feature_id, fres.round_id, fres.test_mode_str));

if ~isempty(save_path)
    [pdir, ~, ~] = fileparts(save_path);
    if ~isempty(pdir) && ~exist(pdir, 'dir')
        mkdir(pdir);
    end
    print(fh, save_path, '-dpng', '-r150');
end
if ~show_fig, close(fh); end

end
