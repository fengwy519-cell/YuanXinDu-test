function [verdict, detail] = compute_theta_slope_acceptance(records, coverage_post, cfg, opts)
% compute_theta_slope_acceptance  (Task 5E Step B) Path B 交付物级 nominal 验收
%
% 用法:
%   [verdict, detail] = compute_theta_slope_acceptance(records_cal, coverage_post, cfg);
%   [verdict, detail] = compute_theta_slope_acceptance(records_cal, coverage_post, cfg, opts);
%
% 取代旧的"单帧高斯 coverage ∈ [0.63, 0.75]"硬门 (诊断 §4 认定为错位指标:
% 交付物是 θ 斜率不确定度, 不是单帧 coverage). Path B (TASK5_DIAGNOSIS_AND_PLAN.md
% §5 Step B) 把验收对齐到 θ 层面:
%
%   PRIMARY (必过, 决定 acceptance_pass):
%     (1) zero-slope: θ_truth=0 时, 每条 ray 跨 z 拟合 u(z)=b+k·z (WLS, σ_used 加权),
%         θ_fake = sens·k. 跨 ray 的 **RMS|θ_fake|** (per pattern) < theta_fake_rms_max
%         (默认 0.005 mrad). RMS 即算法对 θ 的标准不确定度贡献 (HANDOFF §8.2 初衷).
%     (2) chi2 自洽: per critical cell 的 chi2_red = mean((e/σ_used)²) ∈ [0.8, 1.5].
%         post-κ 下 chi2_red 按 κ 定义 ≈1, 故这是"验证 κ 真在工作"的 sanity 门
%         (若崩 → κ 未应用 / 样本不足 / σ_used 异常).
%
%   AUXILIARY (报告, 非阻塞):
%     coverage: per critical cell cov_1σ ≥ 0.50 且 cov_2σ ≥ 0.85. **取消 0.75 上界**
%     (σ_used 偏保守是计量安全, 不罚). 仅报告, 不进 acceptance_pass.
%
% 输入:
%   records        post-κ 校准后的扁平 records (sigma_used 已含 κ; 见
%                  apply_lut_calibration_to_records). 须含 ray_idx/z_idx (Step A).
%   coverage_post  compute_mc_coverage(records_cal) 输出 (cov 辅助门用)
%   cfg            项目 cfg (用 p_um_per_pix / fit_qr_rcond_min)
%   opts (可选):
%     .theta_fake_rms_max_mrad   默认 0.005
%     .chi2_red_lo / .chi2_red_hi 默认 0.8 / 1.5
%     .cov1_min / .cov2_min      默认 0.50 / 0.85
%     .critical_patterns         默认 {'A3','A4','B3'}
%     .critical_z                默认 [-0.5, 0, 0.5]
%     .sens_um_per_pix           默认 cfg.p_um_per_pix (image 侧; |M|=1 量级同 object)
%     .min_z_per_ray             默认 3 (拟合斜率最少 z 点数)
%
% 输出:
%   verdict struct:
%     .acceptance_pass     logical, = zero_slope_pass && chi2_pass
%     .zero_slope_pass     logical
%     .chi2_pass           logical
%     .coverage_aux_pass   logical (非阻塞, 报告用)
%     .theta_fake_rms_max_mrad_observed  double, 跨 pattern 最大的 RMS|θ_fake|
%     .reason              char
%   detail struct:
%     .per_pattern_theta   struct array (pattern, n_rays, rms_x_mrad, rms_y_mrad,
%                          rms_mag_mrad, mean_abs_mrad, max_abs_mrad, p95_abs_mrad)
%     .per_cell_chi2       struct array (pattern, z_mm, chi2_red_u, chi2_red_v, ok)
%     .per_cell_cov_aux    struct array (pattern, z_mm, cov1_u, cov1_v, cov2_u, cov2_v, aux_ok)
%
% 设计: 全部判定逻辑集中此函数 (合成数据可单测); task5_nominal_mc 仅调用+打印.
%       禁 inv() — WLS 走 QR + 左除.

if nargin < 4 || isempty(opts), opts = struct(); end
opts = local_fill_opts(opts, cfg);

assert(isstruct(records) && ~isempty(records), ...
    'compute_theta_slope_acceptance:bad_records', 'records 必须非空 struct array');
assert(isfield(records, 'ray_idx'), ...
    'compute_theta_slope_acceptance:no_ray_idx', ...
    'records 缺 ray_idx (需 Step A build_mc_jobs); 老 records 不支持 zero-slope');

% ============================================================
%  (1) zero-slope: 按 ray 拟斜率 → θ_fake, 按 pattern 聚合 RMS
% ============================================================
ray_all = double([records.ray_idx]);
uniq_rays = unique(ray_all(ray_all > 0));

% 收集 per-ray (pattern, θ_fake_x, θ_fake_y)
ray_pat = {};
ray_tx  = [];
ray_ty  = [];
for r = uniq_rays(:).'
    m = (ray_all == r);
    recs_r = records(m);
    % 过滤: success + finite u/v fit + finite, 正 σ_used
    ok = [recs_r.success] & isfinite([recs_r.u_fit_pix]) & isfinite([recs_r.v_fit_pix]) ...
       & isfinite([recs_r.sigma_used_u_pix]) & isfinite([recs_r.sigma_used_v_pix]) ...
       & ([recs_r.sigma_used_u_pix] > 0) & ([recs_r.sigma_used_v_pix] > 0);
    recs_r = recs_r(ok);
    if numel(recs_r) < opts.min_z_per_ray, continue; end
    z  = [recs_r.z_mm].';
    if numel(unique(z)) < 2, continue; end
    u  = [recs_r.u_fit_pix].';
    v  = [recs_r.v_fit_pix].';
    wu = 1 ./ ([recs_r.sigma_used_u_pix].' .^ 2);
    wv = 1 ./ ([recs_r.sigma_used_v_pix].' .^ 2);
    k_x = local_wls_slope(z, u, wu, cfg);
    k_y = local_wls_slope(z, v, wv, cfg);
    if ~isfinite(k_x) || ~isfinite(k_y), continue; end
    ray_pat{end+1} = recs_r(1).pattern; %#ok<AGROW>
    ray_tx(end+1)  = opts.sens_um_per_pix * k_x; %#ok<AGROW>  θ_fake_x (mrad)
    ray_ty(end+1)  = opts.sens_um_per_pix * k_y; %#ok<AGROW>
end

% 按 pattern 聚合
uniq_pat = unique(ray_pat);
per_pattern = repmat(make_empty_pattern_theta(), numel(uniq_pat), 1);   % 0 ray → 0×1 空
worst_rms = 0;
zero_slope_pass = ~isempty(uniq_pat);   % 无 ray → 不通过 (没数据)
for ip = 1:numel(uniq_pat)
    pm = strcmp(ray_pat, uniq_pat{ip});
    tx = ray_tx(pm);  ty = ray_ty(pm);
    e = per_pattern(ip);
    e.pattern      = uniq_pat{ip};
    e.n_rays       = numel(tx);
    e.rms_x_mrad   = sqrt(mean(tx .^ 2));
    e.rms_y_mrad   = sqrt(mean(ty .^ 2));
    mag = hypot(tx, ty);
    e.rms_mag_mrad = sqrt(mean(mag .^ 2));
    e.mean_abs_mrad = mean(abs([tx, ty]));
    e.max_abs_mrad  = max(abs([tx, ty]));
    e.p95_abs_mrad  = local_quantile(abs([tx, ty]), 0.95);
    per_pattern(ip) = e;
    pat_rms = max(e.rms_x_mrad, e.rms_y_mrad);   % per-axis (对齐 §8.2 abs(θ_x))
    worst_rms = max(worst_rms, pat_rms);
    if pat_rms > opts.theta_fake_rms_max_mrad
        zero_slope_pass = false;
    end
end

% ============================================================
%  (2) chi2 自洽 (per critical cell, 从 records 直接算)
% ============================================================
pat_all = {records.pattern};
z_all   = [records.z_mm];
per_cell_chi2 = make_empty_chi2();
chi2_pass = true;
n_chi2 = 0;
for p = 1:numel(opts.critical_patterns)
    for iz = 1:numel(opts.critical_z)
        m = strcmp(pat_all, opts.critical_patterns{p}) ...
          & (abs(z_all - opts.critical_z(iz)) < 1e-9);
        recs_c = records(m);
        if isempty(recs_c), continue; end
        ok = [recs_c.success] & isfinite([recs_c.e_u_pix]) & isfinite([recs_c.e_v_pix]) ...
           & isfinite([recs_c.sigma_used_u_pix]) & isfinite([recs_c.sigma_used_v_pix]) ...
           & ([recs_c.sigma_used_u_pix] > 0) & ([recs_c.sigma_used_v_pix] > 0);
        recs_c = recs_c(ok);
        if numel(recs_c) < 5, continue; end
        ru = [recs_c.e_u_pix] ./ [recs_c.sigma_used_u_pix];
        rv = [recs_c.e_v_pix] ./ [recs_c.sigma_used_v_pix];
        n_chi2 = n_chi2 + 1;
        ent = make_empty_chi2();
        ent.pattern   = opts.critical_patterns{p};
        ent.z_mm      = opts.critical_z(iz);
        ent.chi2_red_u = mean(ru .^ 2);
        ent.chi2_red_v = mean(rv .^ 2);
        ent.ok = (ent.chi2_red_u >= opts.chi2_red_lo && ent.chi2_red_u <= opts.chi2_red_hi ...
                && ent.chi2_red_v >= opts.chi2_red_lo && ent.chi2_red_v <= opts.chi2_red_hi);
        if ~ent.ok, chi2_pass = false; end
        if n_chi2 == 1, per_cell_chi2 = ent; else, per_cell_chi2(n_chi2) = ent; end %#ok<AGROW>
    end
end
if n_chi2 == 0, chi2_pass = false; end   % 无 critical cell 数据 → 不通过

% ============================================================
%  (3) coverage 辅助门 (非阻塞, 从 coverage_post)
% ============================================================
per_cell_cov = make_empty_cov_aux();
coverage_aux_pass = true;
n_cov = 0;
if nargin >= 2 && isstruct(coverage_post) && ~isempty(coverage_post)
    cp_pat = {coverage_post.pattern};
    cp_z   = [coverage_post.z_mm];
    for p = 1:numel(opts.critical_patterns)
        for iz = 1:numel(opts.critical_z)
            idx = find(strcmp(cp_pat, opts.critical_patterns{p}) ...
                     & (abs(cp_z - opts.critical_z(iz)) < 1e-9), 1);
            if isempty(idx), continue; end
            c = coverage_post(idx);
            n_cov = n_cov + 1;
            ent = make_empty_cov_aux();
            ent.pattern = opts.critical_patterns{p};
            ent.z_mm    = opts.critical_z(iz);
            ent.cov1_u  = c.coverage_1sigma_u;  ent.cov1_v = c.coverage_1sigma_v;
            ent.cov2_u  = c.coverage_2sigma_u;  ent.cov2_v = c.coverage_2sigma_v;
            ent.aux_ok  = (ent.cov1_u >= opts.cov1_min && ent.cov1_v >= opts.cov1_min ...
                        && ent.cov2_u >= opts.cov2_min && ent.cov2_v >= opts.cov2_min);
            if ~ent.aux_ok, coverage_aux_pass = false; end
            if n_cov == 1, per_cell_cov = ent; else, per_cell_cov(n_cov) = ent; end %#ok<AGROW>
        end
    end
else
    coverage_aux_pass = false;   % 没给 coverage → 辅助门未知 (不阻塞)
end

% ============================================================
%  汇总 verdict (PRIMARY = zero_slope && chi2)
% ============================================================
acceptance_pass = zero_slope_pass && chi2_pass;
if acceptance_pass
    reason = sprintf('PASS: RMS|θ_fake|≤%.4f mrad (worst %.4f) + chi2_red∈[%.1f,%.1f]', ...
        opts.theta_fake_rms_max_mrad, worst_rms, opts.chi2_red_lo, opts.chi2_red_hi);
else
    parts = {};
    if ~zero_slope_pass
        parts{end+1} = sprintf('zero-slope FAIL (worst RMS|θ_fake|=%.4f > %.4f mrad)', ...
            worst_rms, opts.theta_fake_rms_max_mrad); %#ok<AGROW>
    end
    if ~chi2_pass
        parts{end+1} = 'chi2_red 自洽 FAIL (κ 校准异常或 critical cell 数据不足)'; %#ok<AGROW>
    end
    reason = strjoin(parts, '; ');
end

verdict = struct( ...
    'acceptance_pass',                  acceptance_pass, ...
    'zero_slope_pass',                  zero_slope_pass, ...
    'chi2_pass',                        chi2_pass, ...
    'coverage_aux_pass',                coverage_aux_pass, ...
    'theta_fake_rms_max_mrad_observed', worst_rms, ...
    'theta_fake_rms_max_mrad_gate',     opts.theta_fake_rms_max_mrad, ...
    'reason',                           reason);

detail = struct( ...
    'per_pattern_theta', per_pattern, ...
    'per_cell_chi2',     per_cell_chi2, ...
    'per_cell_cov_aux',  per_cell_cov);

end


% =========================================================================
function opts = local_fill_opts(opts, cfg)
if ~isfield(opts, 'theta_fake_rms_max_mrad'), opts.theta_fake_rms_max_mrad = 0.005; end
if ~isfield(opts, 'chi2_red_lo'),  opts.chi2_red_lo = 0.8; end
if ~isfield(opts, 'chi2_red_hi'),  opts.chi2_red_hi = 1.5; end
if ~isfield(opts, 'cov1_min'),     opts.cov1_min = 0.50; end
if ~isfield(opts, 'cov2_min'),     opts.cov2_min = 0.85; end
if ~isfield(opts, 'critical_patterns'), opts.critical_patterns = {'A3','A4','B3'}; end
if ~isfield(opts, 'critical_z'),   opts.critical_z = [-0.5, 0, 0.5]; end
if ~isfield(opts, 'min_z_per_ray'), opts.min_z_per_ray = 3; end
if ~isfield(opts, 'sens_um_per_pix')
    if isfield(cfg, 'p_um_per_pix'), opts.sens_um_per_pix = cfg.p_um_per_pix;
    else, opts.sens_um_per_pix = 2.5; end
end
end


function k = local_wls_slope(z, y, w, cfg)
% WLS 斜率 (u/v vs z), 权重 w=1/σ². QR + 左除, 禁 inv(). 病态/退化返回 NaN.
z = z(:); y = y(:); w = w(:);
good = isfinite(z) & isfinite(y) & isfinite(w) & (w > 0);
z = z(good); y = y(good); w = w(good);
if numel(z) < 3 || numel(unique(z)) < 2, k = NaN; return; end
sw = sqrt(w);
X  = [ones(numel(z),1), z] .* [sw, sw];
yw = y .* sw;
[Q, R] = qr(X, 0);
rcm = 1e-12;
if isfield(cfg, 'fit_qr_rcond_min'), rcm = cfg.fit_qr_rcond_min; end
if size(R,1) < 2 || rcond(R) < rcm, k = NaN; return; end
beta = R \ (Q' * yw);
k = beta(2);
end


function q = local_quantile(x, p)
x = sort(x(isfinite(x))); x = x(:).'; n = numel(x);
if n == 0, q = NaN; return; end
if n == 1, q = x; return; end
h = (n - 1) * p + 1; lo = floor(h); hi = min(lo + 1, n); frac = h - lo;
q = x(lo) * (1 - frac) + x(hi) * frac;
end


function e = make_empty_pattern_theta()
e = struct('pattern', '', 'n_rays', 0, ...
    'rms_x_mrad', NaN, 'rms_y_mrad', NaN, 'rms_mag_mrad', NaN, ...
    'mean_abs_mrad', NaN, 'max_abs_mrad', NaN, 'p95_abs_mrad', NaN);
end


function e = make_empty_chi2()
e = struct('pattern', '', 'z_mm', 0, 'chi2_red_u', NaN, 'chi2_red_v', NaN, 'ok', false);
end


function e = make_empty_cov_aux()
e = struct('pattern', '', 'z_mm', 0, ...
    'cov1_u', NaN, 'cov1_v', NaN, 'cov2_u', NaN, 'cov2_v', NaN, 'aux_ok', false);
end
