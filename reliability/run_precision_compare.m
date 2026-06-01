function out = run_precision_compare(mode, opts)
% run_precision_compare  (Task 7+) 同条件下 legacy vs 模板法 并排精度对比
%
% 背景: 流水线不会"legacy 失败自动切模板"—— 估计器由 cfg.estimator_mode 静态选定。
% 本工具就是帮你在**完全相同条件**下, 分别用 legacy 与 template_primary 各跑一遍
% run_precision_scan, 直观看出"小特征/大离焦下模板法是否真的更稳/更准"。
%
% 用法 (本机 MATLAB; 走真实 simulate→fit, 较慢):
%   out = run_precision_compare('pattern', struct('patterns',{{'A1','A2','A3','B3'}}));
%   out = run_precision_compare('z',       struct('pattern','A3'));
%   out = run_precision_compare('nframe',  struct('pattern','B3'));
%
% opts: 同 run_precision_scan (cfg/pattern/patterns/z_list/N_frame/nframe_list/
%       sigma_noise_DN/truth_theta_*/...)。本函数内部覆盖 estimator_mode。
%
% 输出 out: .legacy / .template (各是 run_precision_scan 的输出) + .mode;
%   'pattern' 模式额外打印并排表 (σ_θ / U_k2 / qc 两估计器对照)。

if nargin < 2, opts = struct(); end
if isfield(opts,'cfg') && ~isempty(opts.cfg), cfg0 = opts.cfg; else, cfg0 = cfg_default(); end
if ~isfield(opts,'verbose'), opts.verbose = true; end

% 本次扫描涉及的 pattern 集 → 作为 template_primary 白名单
if strcmpi(mode,'pattern')
    if ~isfield(opts,'patterns'), opts.patterns = {'A1','A2','A3','B3'}; end
    pats = opts.patterns;
else
    if ~isfield(opts,'pattern'), opts.pattern = 'A2'; end
    pats = {opts.pattern};
end

% --- legacy ---
cfg_l = cfg0; cfg_l.estimator_mode = 'legacy';
opts_l = opts; opts_l.cfg = cfg_l; opts_l.verbose = false;
out.legacy = run_precision_scan(mode, opts_l);

% --- template_primary (白名单 = 本次 pattern) ---
cfg_t = cfg0; cfg_t.estimator_mode = 'template_primary';
cfg_t.template_primary_patterns = pats;
opts_t = opts; opts_t.cfg = cfg_t; opts_t.verbose = false;
out.template = run_precision_scan(mode, opts_t);
out.mode = mode;

% --- 并排打印 (pattern 模式) ---
if opts.verbose && strcmpi(mode,'pattern')
    fprintf('\n[legacy vs 模板法 并排对比]  N_frame=%d  σ_noise=%dDN  z=[%s]\n', ...
        get_or(opts,'N_frame',cfg0.N_frame), get_or(opts,'sigma_noise_DN',cfg0.sim_default_sigma_noise_DN), ...
        num2str(get_or(opts,'z_list',cfg0.z_nominal_mm)));
    fprintf('  pat |        legacy σ_θx/U_k2/qc       |      template σ_θx/U_k2/qc       | 优胜\n');
    L = out.legacy.rows; T = out.template.rows;
    for i = 1:numel(L)
        rl = L(i); rt = find_row(T, rl.pattern);
        win = better(rl, rt);
        fprintf('  %-3s | %7.4f / %6.4f / %d           | %7.4f / %6.4f / %d           | %s\n', ...
            rl.pattern, rl.sigma_theta_x_mrad, rl.U_k2_mrad, rl.qc_pass, ...
            rt.sigma_theta_x_mrad, rt.U_k2_mrad, rt.qc_pass, win);
    end
    fprintf('  (qc=0 表示该估计器在此条件下反算失败; 小特征/大离焦常见 legacy=0、template=1)\n');
end
end


% ---- helpers ----
function v = get_or(s,f,d), if isfield(s,f) && ~isempty(s.(f)), v=s.(f); else, v=d; end, end

function r = find_row(rows, pat)
r = [];
for i=1:numel(rows), if strcmp(rows(i).pattern,pat), r=rows(i); return; end, end
if isempty(r)   % 兜底空行
    r = struct('pattern',pat,'sigma_theta_x_mrad',NaN,'U_k2_mrad',NaN,'qc_pass',false);
end
end

function w = better(rl, rt)
% 优胜判定: 先看 qc (能反算者胜), 同 qc 再看 σ_θx 小者
if rl.qc_pass && ~rt.qc_pass, w = 'legacy';
elseif rt.qc_pass && ~rl.qc_pass, w = 'template';
elseif ~rl.qc_pass && ~rt.qc_pass, w = '—(都失败)';
elseif rl.sigma_theta_x_mrad <= rt.sigma_theta_x_mrad, w = 'legacy';
else, w = 'template';
end
end
