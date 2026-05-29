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

% 收集 per-ray (pattern, θ_fake_x/y, 单帧 noise θ-slope 方差 sens²·Var(k_noise))
ray_pat = {};
ray_tx  = [];  ray_ty  = [];
ray_vtx = [];  ray_vty = [];   % 每 ray 的 noise θ-slope 方差 (解析, 由 σ_used 派生)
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
    vk_x = local_wls_slope_var(z, wu);   % Var(k_noise) | 权重 (= 单帧 noise 斜率方差)
    vk_y = local_wls_slope_var(z, wv);
    ray_pat{end+1} = recs_r(1).pattern;             %#ok<AGROW>
    ray_tx(end+1)  = opts.sens_um_per_pix * k_x;    %#ok<AGROW>  θ_fake_x (mrad)
    ray_ty(end+1)  = opts.sens_um_per_pix * k_y;    %#ok<AGROW>
    ray_vtx(end+1) = opts.sens_um_per_pix^2 * vk_x; %#ok<AGROW>  Var(θ_noise_x) 单帧
    ray_vty(end+1) = opts.sens_um_per_pix^2 * vk_y; %#ok<AGROW>
end

% 按 pattern 聚合 + systematic/noise 分解 + N_frame 折算
% E[θ_fake²] = sys_meansq (per-phase bias 斜率, 不随帧平均缩) + noise_meansq (随 /N_frame).
% 交付物每 z 平均 N_frame 帧 → noise 方差 /N_frame, systematic 不变.
Nf = opts.n_frame_avg;
uniq_pat = unique(ray_pat);
per_pattern = repmat(make_empty_pattern_theta(), numel(uniq_pat), 1);   % 0 ray → 0×1 空
worst_rms_nframe = 0;   % gate 用: N_frame 折算后 per-pattern per-axis 最大 RMS
worst_rms_1frame = 0;   % 参考: 单帧
zero_slope_pass = ~isempty(uniq_pat);   % 无 ray → 不通过 (没数据)
for ip = 1:numel(uniq_pat)
    pm = strcmp(ray_pat, uniq_pat{ip});
    tx = ray_tx(pm);  ty = ray_ty(pm);
    e = per_pattern(ip);
    e.pattern      = uniq_pat{ip};
    e.n_rays       = numel(tx);
    e.n_frame_avg  = Nf;
    % 单帧 RMS (观测)
    ms_x = mean(tx .^ 2);  ms_y = mean(ty .^ 2);
    e.rms_x_mrad   = sqrt(ms_x);
    e.rms_y_mrad   = sqrt(ms_y);
    mag = hypot(tx, ty);
    e.rms_mag_mrad = sqrt(mean(mag .^ 2));
    e.mean_abs_mrad = mean(abs([tx, ty]));
    e.max_abs_mrad  = max(abs([tx, ty]));
    e.p95_abs_mrad  = local_quantile(abs([tx, ty]), 0.95);
    % systematic / noise 分解
    noise_ms_x = mean(ray_vtx(pm));   % E[Var(θ_noise_x)] 单帧 (解析)
    noise_ms_y = mean(ray_vty(pm));
    sys_ms_x = max(0, ms_x - noise_ms_x);
    sys_ms_y = max(0, ms_y - noise_ms_y);
    e.theta_sys_x_mrad      = sqrt(sys_ms_x);
    e.theta_sys_y_mrad      = sqrt(sys_ms_y);
    e.theta_noise_1f_x_mrad = sqrt(noise_ms_x);
    e.theta_noise_1f_y_mrad = sqrt(noise_ms_y);
    % N_frame 折算 (交付物等效)
    e.rms_x_nframe_mrad = sqrt(sys_ms_x + noise_ms_x / Nf);
    e.rms_y_nframe_mrad = sqrt(sys_ms_y + noise_ms_y / Nf);
    per_pattern(ip) = e;
    pat_rms_nf = max(e.rms_x_nframe_mrad, e.rms_y_nframe_mrad);   % gate 用折算量, per-axis
    worst_rms_nframe = max(worst_rms_nframe, pat_rms_nf);
    worst_rms_1frame = max(worst_rms_1frame, max(e.rms_x_mrad, e.rms_y_mrad));
    if pat_rms_nf > opts.theta_fake_rms_max_mrad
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
    reason = sprintf(['PASS: N_frame=%d 折算 RMS|θ_fake|≤%.4f mrad (worst %.4f; ', ...
        '单帧 %.4f) + chi2_red∈[%.1f,%.1f]'], ...
        Nf, opts.theta_fake_rms_max_mrad, worst_rms_nframe, worst_rms_1frame, ...
        opts.chi2_red_lo, opts.chi2_red_hi);
else
    parts = {};
    if ~zero_slope_pass
        parts{end+1} = sprintf(['zero-slope FAIL (N_frame=%d 折算 worst RMS|θ_fake|=', ...
            '%.4f > %.4f mrad; 单帧 %.4f)'], ...
            Nf, worst_rms_nframe, opts.theta_fake_rms_max_mrad, worst_rms_1frame); %#ok<AGROW>
    end
    if ~chi2_pass
        parts{end+1} = 'chi2_red 自洽 FAIL (κ 校准异常或 critical cell 数据不足)'; %#ok<AGROW>
    end
    reason = strjoin(parts, '; ');
end

verdict = struct( ...
    'acceptance_pass',                   acceptance_pass, ...
    'zero_slope_pass',                   zero_slope_pass, ...
    'chi2_pass',                         chi2_pass, ...
    'coverage_aux_pass',                 coverage_aux_pass, ...
    'theta_fake_rms_max_mrad_observed',  worst_rms_nframe, ...   % N_frame 折算 (gate 量)
    'theta_fake_rms_1frame_max_mrad',    worst_rms_1frame, ...   % 单帧参考
    'theta_fake_rms_max_mrad_gate',      opts.theta_fake_rms_max_mrad, ...
    'n_frame_avg',                       Nf, ...
    'reason',                            reason);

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
if ~isfield(opts, 'n_frame_avg')   % 交付物每 z 平均的帧数 (zero-slope noise 折算用)
    if isfield(cfg, 'N_frame') && isfinite(cfg.N_frame) && cfg.N_frame >= 1
        opts.n_frame_avg = double(cfg.N_frame);
    else
        opts.n_frame_avg = 10;
    end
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


function vk = local_wls_slope_var(z, w)
% WLS 斜率估计量方差 Var(k) = Sww / (Sww*Swzz - Swz²), 权重 w=1/σ².
% 即 (XᵀWX)⁻¹ 的 (2,2) 元 (显式 2×2, 禁 inv). 病态/退化返回 NaN.
z = z(:); w = w(:);
good = isfinite(z) & isfinite(w) & (w > 0);
z = z(good); w = w(good);
if numel(z) < 3 || numel(unique(z)) < 2, vk = NaN; return; end
Sww  = sum(w);
Swz  = sum(w .* z);
Swzz = sum(w .* z .^ 2);
D = Sww * Swzz - Swz ^ 2;
if ~(D > 0), vk = NaN; return; end
vk = Sww / D;
end


function q = local_quantile(x, p)
x = sort(x(isfinite(x))); x = x(:).'; n = numel(x);
if n == 0, q = NaN; return; end
if n == 1, q = x; return; end
h = (n - 1) * p + 1; lo = floor(h); hi = min(lo + 1, n); frac = h - lo;
q = x(lo) * (1 - frac) + x(hi) * frac;
end


function e = make_empty_pattern_theta()
e = struct('pattern', '', 'n_rays', 0, 'n_frame_avg', NaN, ...
    'rms_x_mrad', NaN, 'rms_y_mrad', NaN, 'rms_mag_mrad', NaN, ...
    'rms_x_nframe_mrad', NaN, 'rms_y_nframe_mrad', NaN, ...
    'theta_sys_x_mrad', NaN, 'theta_sys_y_mrad', NaN, ...
    'theta_noise_1f_x_mrad', NaN, 'theta_noise_1f_y_mrad', NaN, ...
    'mean_abs_mrad', NaN, 'max_abs_mrad', NaN, 'p95_abs_mrad', NaN);
end


function e = make_empty_chi2()
e = struct('pattern', '', 'z_mm', 0, 'chi2_red_u', NaN, 'chi2_red_v', NaN, 'ok', false);
end


function e = make_empty_cov_aux()
e = struct('pattern', '', 'z_mm', 0, ...
    'cov1_u', NaN, 'cov1_v', NaN, 'cov2_u', NaN, 'cov2_v', NaN, 'aux_ok', false);
end
