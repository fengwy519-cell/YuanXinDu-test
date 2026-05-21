function plot_uncertainty_budget(U, save_path, show_fig)
% plot_uncertainty_budget  绘制不确定度预算条形图
%
% 用法:
%   plot_uncertainty_budget(U);
%   plot_uncertainty_budget(U, 'budget.png');
%
% 输入:
%   U          来自 compute_uncertainty_raw, 必含 U.budget_table
%   save_path  (可选) char

if nargin < 2, save_path = ''; end
if nargin < 3, show_fig  = false; end
if ~isfield(U, 'budget_table') || isempty(U.budget_table)
    warning('plot_uncertainty_budget:no_data', 'no budget_table, skipping');
    return;
end

T = U.budget_table;
vis = 'off'; if show_fig, vis = 'on'; end
fh = figure('Visible', vis, 'Position', [100, 100, 900, 500]);

subplot(1, 2, 1);
bar(T.contrib_mrad);
set(gca, 'XTick', 1:height(T), 'XTickLabel', T.term);
xtickangle(30);
ylabel('contribution (mrad)');
title('Uncertainty contributions (k=1)');
grid on;

subplot(1, 2, 2);
bar(T.pct);
set(gca, 'XTick', 1:height(T), 'XTickLabel', T.term);
xtickangle(30);
ylabel('pct (%)');
title(sprintf('Contribution share (U_{raw,k=2}=%.4g mrad)', U.U_raw_k2_mrad));
grid on;

sgtitle(sprintf('Uncertainty budget (mode=%s)', U.test_mode_str));

if ~isempty(save_path)
    [pdir, ~, ~] = fileparts(save_path);
    if ~isempty(pdir) && ~exist(pdir, 'dir')
        mkdir(pdir);
    end
    print(fh, save_path, '-dpng', '-r150');
end
if ~show_fig, close(fh); end

end
