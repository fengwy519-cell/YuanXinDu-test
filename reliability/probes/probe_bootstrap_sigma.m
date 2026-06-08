function out = probe_bootstrap_sigma(probe_opts)
% probe_bootstrap_sigma  (Task 5E 探针 2) B3 协方差低估: 多盆地/重尾 vs 公式 bug
%
% 用法 (项目根目录, Octave/MATLAB):
%   probe_bootstrap_sigma();
%   out = probe_bootstrap_sigma(struct('n_seeds', 80));
%
% 背景 (见 docs/archive/TASK5_DIAGNOSIS_AND_PLAN.md §2.2 / §6 探针2):
%   B3 z=0 真实散布 std≈0.03-0.04 pix, 但 Hessian σ_fit≈0.0006-0.0008 pix,
%   κ=35-55. 细单线弱可辨识, CRLB/Hessian 系统低估方差.
%
% 方法:
%   固定 (pattern, z, phase=0.50), 跑 n_seeds 个 noise 实现 (nominal noise),
%   收集 u_fit/v_fit 与 Hessian σ_fit, 比较:
%     empirical_std = std(u_fit)             真实 MC 散布 (无偏 n-1)
%     hessian_sigma = median(sigma_fit_u)    协方差层报告
%     ratio_eh      = empirical_std / hessian_sigma     ( = 需要的 κ)
%   形态判别 (区分两个子假设):
%     robust_sigma  = MAD(u_fit)/0.6745      抗 outlier 的散布
%     ratio_er      = empirical_std / robust_sigma
%       ratio_er >> 1  → 重尾/多盆地 (有 outlier 逃逸) → CRLB 不适用细线,
%                        改用 empirical/bootstrap σ (+ outlier 处理).
%       ratio_er ≈ 1   → 收敛点单峰集中, 但 Hessian 仍系统偏小 →
%                        template_center_covariance 公式 / CRLB 适用性问题.
%
%   A4 z=0 作为阳性对照 (健康 cell): 预期 ratio_eh ≈ 1, 印证探针机制可信.
%
% 输出 out: struct array, 每行一个 (pattern, z) 的统计 summary.

% ---------- 路径 ----------
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = pwd; else, proj_root = fileparts(fileparts(this_file)); end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image; catch, end
    try, pkg load optim;  catch, end
    addpath(fullfile(proj_root, 'octave_compat'), '-begin');
end

% ---------- 选项 ----------
if nargin < 1 || isempty(probe_opts), probe_opts = struct(); end
% cells: {pattern, z_mm}.  B3 z=0 为主诊断; A4 z=0 为健康对照.
if ~isfield(probe_opts, 'cells')
    probe_opts.cells = {'B3', 0; 'A4', 0};
end
if ~isfield(probe_opts, 'n_seeds'),   probe_opts.n_seeds   = 60;  end
if ~isfield(probe_opts, 'phase'),     probe_opts.phase     = 0.50; end
if ~isfield(probe_opts, 'noise_DN'),  probe_opts.noise_DN  = 20;  end   % nominal
if ~isfield(probe_opts, 'seed_base'), probe_opts.seed_base = uint32(3000); end

cfg = cfg_default();
N   = cfg.sim_default_window_pix;
n_seeds = double(probe_opts.n_seeds);

w_state = warning('off', 'all');
cleanup = onCleanup(@() warning(w_state));

fprintf('\n================================================================\n');
fprintf('  探针 2: bootstrap σ vs Hessian σ  (n_seeds=%d, phase=%.2f, noise=%g DN)\n', ...
    n_seeds, probe_opts.phase, probe_opts.noise_DN);
fprintf('================================================================\n');

out = struct('pattern',{},'z_mm',{},'n_used',{}, ...
    'empirical_std_u',{},'empirical_std_v',{}, ...
    'robust_std_u',{},'robust_std_v',{}, ...
    'hessian_sigma_u',{},'hessian_sigma_v',{}, ...
    'ratio_eh_u',{},'ratio_eh_v',{},'ratio_er_u',{},'ratio_er_v',{}, ...
    'bias_u',{},'bias_v',{},'success_rate',{},'low_obs_rate',{});

for ic = 1:size(probe_opts.cells, 1)
  pat = probe_opts.cells{ic, 1};
  z   = probe_opts.cells{ic, 2};
  spec = build_feature_spec(pat, cfg);
  u_true = N/2 + probe_opts.phase;  v_true = N/2 + probe_opts.phase;

  u_fit = nan(n_seeds,1); v_fit = nan(n_seeds,1);
  sg_u  = nan(n_seeds,1); sg_v  = nan(n_seeds,1);
  ok    = false(n_seeds,1); lowo = false(n_seeds,1);

  t0 = tic;
  for s = 1:n_seeds
    params = struct('u_true_pix',u_true,'v_true_pix',v_true,'z_defocus_mm',z, ...
      'bg_DN',cfg.sim_default_bg_DN,'bg_tilt_u_DN_per_pix',0,'bg_tilt_v_DN_per_pix',0, ...
      'sigma_noise_DN',probe_opts.noise_DN,'window_size_pix',N, ...
      'seed', uint32(probe_opts.seed_base + uint32(s)));
    patch = simulate_feature_patch(spec, params, cfg);
    res = fit_template_center(patch.I_DN, spec, N/2, N/2, z, cfg, struct());
    u_fit(s) = res.u_fit_pix;  v_fit(s) = res.v_fit_pix;
    sg_u(s)  = res.sigma_center_u_pix;  sg_v(s) = res.sigma_center_v_pix;
    ok(s)    = logical(res.success);
    if isstruct(res.covariance) && isfield(res.covariance,'low_observability')
      lowo(s) = logical(res.covariance.low_observability);
    end
  end
  el = toc(t0);

  use = ok & isfinite(u_fit) & isfinite(v_fit);
  nu  = sum(use);
  eu = u_fit(use); ev = v_fit(use);
  su = std(eu, 0); sv = std(ev, 0);                       % empirical std
  ru = local_mad_sigma(eu); rv = local_mad_sigma(ev);     % robust std
  hu = median(sg_u(use & isfinite(sg_u)));                % Hessian σ (median)
  hv = median(sg_v(use & isfinite(sg_v)));
  bu = mean(eu) - u_true; bv = mean(ev) - v_true;

  rec = struct('pattern',pat,'z_mm',z,'n_used',nu, ...
    'empirical_std_u',su,'empirical_std_v',sv, ...
    'robust_std_u',ru,'robust_std_v',rv, ...
    'hessian_sigma_u',hu,'hessian_sigma_v',hv, ...
    'ratio_eh_u',su/max(eps,hu),'ratio_eh_v',sv/max(eps,hv), ...
    'ratio_er_u',su/max(eps,ru),'ratio_er_v',sv/max(eps,rv), ...
    'bias_u',bu,'bias_v',bv, ...
    'success_rate',mean(ok),'low_obs_rate',mean(lowo));
  out(end+1) = rec; %#ok<AGROW>

  fprintf('\n---- %s z=%+.2f  (n_used=%d/%d, %.1fs, %.2fs/fit) ----\n', ...
      pat, z, nu, n_seeds, el, el/n_seeds);
  fprintf('  empirical std   u=%.5f  v=%.5f  pix\n', su, sv);
  fprintf('  robust   std    u=%.5f  v=%.5f  pix  (MAD/0.6745)\n', ru, rv);
  fprintf('  Hessian  σ_fit  u=%.5f  v=%.5f  pix  (median)\n', hu, hv);
  fprintf('  ratio emp/Hess  u=%6.2f  v=%6.2f   (= 需要的 κ)\n', rec.ratio_eh_u, rec.ratio_eh_v);
  fprintf('  ratio emp/robust u=%5.2f  v=%6.2f   (>>1 → 重尾/多盆地)\n', rec.ratio_er_u, rec.ratio_er_v);
  fprintf('  bias            u=%+.5f v=%+.5f pix\n', bu, bv);
  fprintf('  success=%.0f%%  low_obs=%.0f%%\n', 100*rec.success_rate, 100*rec.low_obs_rate);
  q = quantile_local(eu, [0 .05 .25 .5 .75 .95 1]);
  fprintf('  u_fit-quantiles(0/5/25/50/75/95/100%%): ');
  fprintf('%+.4f ', q - u_true); fprintf(' (相对真值)\n');
end

% ---------- 判读 (针对第一个 cell, 默认 B3) ----------
fprintf('\n================================================================\n');
fprintf('  判读 (主 cell: %s z=%+.2f)\n', out(1).pattern, out(1).z_mm);
fprintf('----------------------------------------------------------------\n');
o = out(1);
fprintf('  empirical/Hessian = %.1f → 确认协方差低估 (κ 需 ~%.0f)\n', ...
    o.ratio_eh_u, o.ratio_eh_u);
if o.ratio_er_u > 1.8 || o.ratio_er_v > 1.8
  fprintf('  empirical/robust = %.2f (>>1) → 重尾/多盆地: 有 outlier 逃逸.\n', o.ratio_er_u);
  fprintf('    → CRLB 不适用细线; Step C 应改用 empirical/bootstrap σ (+ outlier 处理),\n');
  fprintf('      而非修 Hessian 公式.\n');
else
  fprintf('  empirical/robust = %.2f (≈1) → 收敛点单峰集中, 但 Hessian 仍系统偏小.\n', o.ratio_er_u);
  fprintf('    → Step C 应查 template_center_covariance 公式 / σ_residual 因子,\n');
  fprintf('      或确认 CRLB 在此特征的适用性.\n');
end
if numel(out) >= 2
  fprintf('  对照 %s z=%+.2f: emp/Hess=%.2f (健康 cell 应 ≈1, 印证探针可信).\n', ...
      out(2).pattern, out(2).z_mm, out(2).ratio_eh_u);
end
fprintf('================================================================\n\n');

% ---------- 落盘 ----------
outdir = fullfile(proj_root, 'output', 'probe');
if exist(outdir,'dir')~=7, mkdir(outdir); end
ts = datestr(now, 'yyyymmddTHHMMSS');
try
  save(fullfile(outdir, sprintf('probe_bootstrap_sigma_%s.mat', ts)), 'out');
catch, end

end


% =====================================================================
function s = local_mad_sigma(x)
% 稳健 σ 估计: MAD / 0.6745 (高斯下等于 std)
x = x(isfinite(x));
if isempty(x), s = NaN; return; end
s = median(abs(x - median(x))) / 0.6745;
end

function q = quantile_local(x, p)
% 简易分位数 (linear interp), 不依赖 statistics 包.
% 全部按行向量算, 避免 列x(lo) 与 行frac 广播成外积.
x = sort(x(isfinite(x)));  x = x(:).';   % 行向量
p = p(:).';                              % 行向量
n = numel(x);
if n == 0, q = nan(size(p)); return; end
if n == 1, q = repmat(x, size(p)); return; end
h = (n - 1) * p + 1;
lo = floor(h);  hi = min(lo + 1, n);  frac = h - lo;
q = x(lo) .* (1 - frac) + x(hi) .* frac;
end
