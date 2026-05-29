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
%     (1) zero-slope: θ_truth=0 时, 每条 ray(measurement/phase) 先把同 (ray,z) 的
%         n_frames 帧平均成 per-z 质心, 再跨 z 拟合 u(z)=b+k·z (WLS, σ_used 加权),
%         θ_fake = sens·k. 跨 ray 的 **帧平均 RMS|θ_fake|** (per pattern) < theta_fake_rms_max
%         (默认 0.005 mrad). 帧平均直接复现交付物 (随机噪声随帧缩 ~1/√N_frame, 跨相位
%         systematic 不缩), **无 σ 代理**; 兼报单帧 RMS (rms_x_mrad) 作参考.
%         (n_frames=1 时帧平均==单帧.) RMS 即算法对 θ 的标准不确定度贡献 (HANDOFF §8.2).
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
%     .theta_fake_rms_max_mrad_observed  double, 帧平均 RMS|θ_fake| 跨 pattern 最大 (gate 量)
%     .theta_fake_rms_1frame_max_mrad    double, 单帧 RMS 跨 pattern 最大 (参考)
%     .n_frame_avg                       double, 检测到的帧数 (per (ray,z))
%     .reason              char
%   detail struct:
%     .per_pattern_theta   struct array (pattern, n_rays, n_frames, rms_x_mrad/_y(单帧),
%                          rms_x_nframe_mrad/_y(帧平均=gate), rms_mag_mrad, mean/max/p95_abs_mrad)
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
%  (1) zero-slope: 按 ray 分组 → (ray,z) 帧平均 → per-z 质心 → WLS 拟斜率 → θ_fake
%  直接测交付物 θ_fake (随机噪声随帧平均缩, 跨相位 systematic 不缩), 无 σ 代理.
%  n_frames=1 时 nframe 量 == 1frame 量 (退化为单帧).
% ============================================================
ray_all = double([records.ray_idx]);
uniq_rays = unique(ray_all(ray_all > 0));

ray_pat    = {};
ray_tx_avg = [];  ray_ty_avg = [];   % 帧平均 (交付物) θ_fake
ray_tx_1f  = [];  ray_ty_1f  = [];   % 单帧 (frame_idx==1) θ_fake, 参考
n_frames_seen = 1;
for r = uniq_rays(:).'
    recs_r = records(ray_all == r);
    ok = [recs_r.success] & isfinite([recs_r.u_fit_pix]) & isfinite([recs_r.v_fit_pix]) ...
       & isfinite([recs_r.sigma_used_u_pix]) & isfinite([recs_r.sigma_used_v_pix]) ...
       & ([recs_r.sigma_used_u_pix] > 0) & ([recs_r.sigma_used_v_pix] > 0);
    recs_r = recs_r(ok);
    if isempty(recs_r), continue; end
    zr = [recs_r.z_mm];
    uz = unique(zr);
    if numel(uz) < opts.min_z_per_ray, continue; end
    nz = numel(uz);
    zc  = zeros(nz,1);
    ubar = zeros(nz,1); vbar = zeros(nz,1); sbu = zeros(nz,1); sbv = zeros(nz,1);
    u1 = zeros(nz,1); v1 = zeros(nz,1); s1u = zeros(nz,1); s1v = zeros(nz,1);
    for iz = 1:nz
        rz = recs_r(zr == uz(iz));
        zc(iz) = uz(iz);
        % 帧平均: per-z 质心均值 (交付物). 权重用 mean(σ_used) — 帧数跨 z 相同, 相对权重不变.
        ubar(iz) = mean([rz.u_fit_pix]);  vbar(iz) = mean([rz.v_fit_pix]);
        sbu(iz)  = mean([rz.sigma_used_u_pix]);  sbv(iz) = mean([rz.sigma_used_v_pix]);
        n_frames_seen = max(n_frames_seen, numel(rz));
        % 单帧参考: 取 frame_idx==1 (无则取第一条)
        fr = rz([rz.frame_idx] == 1);
        if isempty(fr), fr = rz(1); else, fr = fr(1); end
        u1(iz) = fr.u_fit_pix;  v1(iz) = fr.v_fit_pix;
        s1u(iz) = fr.sigma_used_u_pix;  s1v(iz) = fr.sigma_used_v_pix;
    end
    if numel(unique(zc)) < 2, continue; end
    k_x_avg = local_wls_slope(zc, ubar, 1 ./ sbu .^ 2, cfg);
    k_y_avg = local_wls_slope(zc, vbar, 1 ./ sbv .^ 2, cfg);
    if ~isfinite(k_x_avg) || ~isfinite(k_y_avg), continue; end
    k_x_1f = local_wls_slope(zc, u1, 1 ./ s1u .^ 2, cfg);
    k_y_1f = local_wls_slope(zc, v1, 1 ./ s1v .^ 2, cfg);
    ray_pat{end+1}    = recs_r(1).pattern;              %#ok<AGROW>
    ray_tx_avg(end+1) = opts.sens_um_per_pix * k_x_avg; %#ok<AGROW>
    ray_ty_avg(end+1) = opts.sens_um_per_pix * k_y_avg; %#ok<AGROW>
    ray_tx_1f(end+1)  = opts.sens_um_per_pix * k_x_1f;  %#ok<AGROW>
    ray_ty_1f(end+1)  = opts.sens_um_per_pix * k_y_1f;  %#ok<AGROW>
end

% 按 pattern 聚合: gate 用帧平均 (交付物) RMS|θ_fake|; 兼报单帧参考.
uniq_pat = unique(ray_pat);
per_pattern = repmat(make_empty_pattern_theta(), numel(uniq_pat), 1);   % 0 ray → 0×1 空
worst_rms_nframe = 0;   % gate 量: 帧平均 per-pattern per-axis 最大 RMS
worst_rms_1frame = 0;   % 参考: 单帧
zero_slope_pass = ~isempty(uniq_pat);   % 无 ray → 不通过 (没数据)
for ip = 1:numel(uniq_pat)
    pm = strcmp(ray_pat, uniq_pat{ip});
    txa = ray_tx_avg(pm);  tya = ray_ty_avg(pm);
    tx1 = ray_tx_1f(pm);   ty1 = ray_ty_1f(pm);
    e = per_pattern(ip);
    e.pattern  = uniq_pat{ip};
    e.n_rays   = numel(txa);
    e.n_frames = n_frames_seen;
    e.rms_x_mrad        = sqrt(mean(tx1 .^ 2));   % 单帧参考
    e.rms_y_mrad        = sqrt(mean(ty1 .^ 2));
    e.rms_x_nframe_mrad = sqrt(mean(txa .^ 2));   % 帧平均 (交付物) — gate
    e.rms_y_nframe_mrad = sqrt(mean(tya .^ 2));
    maga = hypot(txa, tya);
    e.rms_mag_mrad  = sqrt(mean(maga .^ 2));
    e.mean_abs_mrad = mean(abs([txa, tya]));
    e.max_abs_mrad  = max(abs([txa, tya]));
    e.p95_abs_mrad  = local_quantile(abs([txa, tya]), 0.95);
    per_pattern(ip) = e;
    pat_rms_nf = max(e.rms_x_nframe_mrad, e.rms_y_nframe_mrad);   % gate per-axis
    worst_rms_nframe = max(worst_rms_nframe, pat_rms_nf);
    worst_rms_1frame = max(worst_rms_1frame, max(e.rms_x_mrad, e.rms_y_mrad));
    if pat_rms_nf > opts.theta_fake_rms_max_mrad
        zero_slope_pass = false;
    end
end
Nf = n_frames_seen;   % 实际检测到的帧数 (供 verdict/reason)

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
    reason = sprintf(['PASS: %d 帧平均 RMS|θ_fake|≤%.4f mrad (worst %.4f; ', ...
        '单帧 %.4f) + chi2_red∈[%.1f,%.1f]'], ...
        Nf, opts.theta_fake_rms_max_mrad, worst_rms_nframe, worst_rms_1frame, ...
        opts.chi2_red_lo, opts.chi2_red_hi);
else
    parts = {};
    if ~zero_slope_pass
        parts{end+1} = sprintf(['zero-slope FAIL (%d 帧平均 worst RMS|θ_fake|=', ...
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
e = struct('pattern', '', 'n_rays', 0, 'n_frames', 0, ...
    'rms_x_mrad', NaN, 'rms_y_mrad', NaN, 'rms_mag_mrad', NaN, ...
    'rms_x_nframe_mrad', NaN, 'rms_y_nframe_mrad', NaN, ...
    'mean_abs_mrad', NaN, 'max_abs_mrad', NaN, 'p95_abs_mrad', NaN);
end


function e = make_empty_chi2()
e = struct('pattern', '', 'z_mm', 0, 'chi2_red_u', NaN, 'chi2_red_v', NaN, 'ok', false);
end


function e = make_empty_cov_aux()
e = struct('pattern', '', 'z_mm', 0, ...
    'cov1_u', NaN, 'cov1_v', NaN, 'cov2_u', NaN, 'cov2_v', NaN, 'aux_ok', false);
end
