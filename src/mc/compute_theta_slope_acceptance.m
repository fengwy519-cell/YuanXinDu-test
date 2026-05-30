function [verdict, detail] = compute_theta_slope_acceptance(records, coverage_post, cfg, opts)
% compute_theta_slope_acceptance  (Task 5E, 数学家重构) Path B nominal 验收
%
% 用法:
%   [verdict, detail] = compute_theta_slope_acceptance(records_cal, coverage_post, cfg);
%   [verdict, detail] = compute_theta_slope_acceptance(records_cal, coverage_post, cfg, opts);
%
% 重构动机 (审视框架后): 旧的"RMS|θ_fake| ≤ 孤立阈值"门在数学上欠定且与下游 Task 7 的
% U(θ) 预算判定冗余; chi2 门因 κ=sqrt(mean(r²)) 的定义而同义反复. nominal MC 真正该
% 验证的是**算法本身的两个性质**, 绝对预算下沉 Task 7 (含全部不确定度项):
%
%   PRIMARY (必过, 决定 acceptance_pass):
%     (1) 无偏性: θ_truth=0 时每条 ray(phase) 帧平均→per-z 质心→WLS 拟斜率→θ_fake.
%         bias_θ = mean(θ_fake) 应≈0 (算法不伪造净远心度斜率).
%         门: |bias_θ| ≤ bias_frac·u_target  (u_target=U_raw_target_k2/2; 默认 1/5).
%     (2) θ 层传播一致性 κ_θ: κ_θ = u_alg / U_wp, 其中
%           u_alg = std(θ_fake) 跨 ray  (实测算法标准不确定度, 帧平均)
%           U_wp  = 用单测量内 (within-phase) 每 z 帧 std 传播的 WLS U(θ) (= 交付物会报告的 U)
%         (E5 修复: θ_fake 斜率与 U_wp 同用 within-phase 帧散布 1/umu² 加权, 使 κ_θ 是
%          "同一估计量的实测散布 ÷ 其解析 SE", 纯噪声 → 1; 否则权重 z-形状不同会假性 ≠1)
%         κ_θ≈1 → 传播诚实; κ_θ>1 → 单测量 U(θ) 低估跨相位 θ 散布 (= θ 层 σ_model 因子,
%         需 σ_model 覆盖). 门: κ_θ ≤ kappa_theta_max (默认 2.0, 宽松 sanity).
%         注: κ_θ 不像 chi2 同义反复 — 它检验帧平均高斯性/跨 z 独立性/跨相位 systematic.
%
%   AUXILIARY (仅报告, 非阻塞):
%     chi2_red (per critical cell; κ>1 时同义反复≈1, 仅抓 σ_fit 过保守), coverage.
%
%   报告 (喂下游): u_alg(worst) → Task 7 绝对预算 U(θ)≤U_target; κ_θ → Task 6 σ_model.
%
% 输入:
%   records        post-κ 校准后扁平 records (含 ray_idx/z_idx/frame_idx; 多帧 MC).
%   coverage_post  compute_mc_coverage(records_cal) 输出 (cov 辅助门用)
%   cfg            项目 cfg (p_um_per_pix / fit_qr_rcond_min / U_raw_target_k2_mrad)
%   opts (可选):
%     .bias_frac         默认 0.2   (无偏门 = bias_frac·u_target)
%     .kappa_theta_max   默认 2.0   (传播一致性门)
%     .chi2_red_lo / _hi 默认 0.8 / 1.5  (AUX)
%     .cov1_min / _2_min 默认 0.50 / 0.85 (AUX)
%     .critical_patterns / .critical_z / .sens_um_per_pix / .min_z_per_ray
%
% 输出:
%   verdict struct: .acceptance_pass(=unbiased_pass && kappa_theta_pass), .unbiased_pass,
%     .kappa_theta_pass, .chi2_sanity_pass(AUX), .coverage_aux_pass(AUX),
%     .worst_abs_bias_mrad, .bias_gate_mrad, .worst_kappa_theta, .kappa_theta_max,
%     .worst_u_alg_mrad(→Task7), .u_target_mrad, .n_frame_avg, .reason
%   detail struct:
%     .per_pattern_theta   (pattern, n_rays, n_frames, rms_x/y(单帧), rms_x/y_nframe(帧平均含bias),
%                          bias_x/y, u_alg_x/y, U_wp_x/y, kappa_theta_x/y, mean/max/p95_abs)
%     .per_cell_chi2 / .per_cell_cov_aux  (AUX)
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
%  (1) zero-slope (数学家重构): nominal 验收 = 无偏性 + θ 层传播一致性 κ_θ
%  按 ray 分组 → (ray,z) 帧平均 → per-z 质心 → WLS 拟斜率 → θ_fake. per pattern/axis:
%    - bias_θ = mean(θ_fake)  : 算法是否伪造净远心度斜率 (应≈0)  [PRIMARY 无偏门]
%    - u_alg  = std(θ_fake)   : 实测算法标准不确定度 (帧平均) → Task 7 预算 (报告)
%    - U_wp   = 单测量内 within-phase 帧 std 传播的 WLS U(θ) (= 交付物会报告的 U)
%    - κ_θ    = u_alg / U_wp  : 跨相位 systematic 相对单测量噪声的倍率 (θ 层 σ_model 因子)
%                              [PRIMARY 传播一致性门: κ_θ ≤ kappa_theta_max]
%  绝对预算 U(θ)≤0.05 下沉 Task 7 (含 stage/rep/model 全项), 此处不设孤立 RMS 门.
% ============================================================
ray_all = double([records.ray_idx]);
uniq_rays = unique(ray_all(ray_all > 0));

ray_pat    = {};
ray_tx_avg = [];  ray_ty_avg = [];   % 帧平均 θ_fake
ray_tx_1f  = [];  ray_ty_1f  = [];   % 单帧 θ_fake (参考)
ray_Uwp_x  = [];  ray_Uwp_y  = [];   % within-phase 传播 U(θ) per ray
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
    zc   = zeros(nz,1);
    ubar = zeros(nz,1); vbar = zeros(nz,1); sbu = zeros(nz,1); sbv = zeros(nz,1);
    u1 = zeros(nz,1); v1 = zeros(nz,1); s1u = zeros(nz,1); s1v = zeros(nz,1);
    umu = nan(nz,1); umv = nan(nz,1);   % per-z 帧平均质心的 within-phase 不确定度
    for iz = 1:nz
        rz = recs_r(zr == uz(iz));
        nfz = numel(rz);
        zc(iz) = uz(iz);
        ubar(iz) = mean([rz.u_fit_pix]);  vbar(iz) = mean([rz.v_fit_pix]);
        sbu(iz)  = mean([rz.sigma_used_u_pix]);  sbv(iz) = mean([rz.sigma_used_v_pix]);
        n_frames_seen = max(n_frames_seen, nfz);
        if nfz >= 2   % within-phase per-z 帧 std → per-z 均值不确定度 = std/sqrt(nfz)
            umu(iz) = std([rz.u_fit_pix], 0) / sqrt(nfz);
            umv(iz) = std([rz.v_fit_pix], 0) / sqrt(nfz);
        end
        fr = rz([rz.frame_idx] == 1);
        if isempty(fr), fr = rz(1); else, fr = fr(1); end
        u1(iz) = fr.u_fit_pix;  v1(iz) = fr.v_fit_pix;
        s1u(iz) = fr.sigma_used_u_pix;  s1v(iz) = fr.sigma_used_v_pix;
    end
    if numel(unique(zc)) < 2, continue; end
    % E5 修复: κ_θ 分子(帧平均斜率 θ_fake→u_alg)与分母(U_wp)须用同一权重, 否则纯噪声下
    % κ_θ≠1 (σ_used(z) 与 within-phase 帧散布 umu(z) 的 z-形状不同造成假象). U_wp 用 umu
    % 加权 → 斜率也用 1/umu²; umu 不全有限(单帧)时回退 σ_used 权重(此时 U_wp=NaN、κ_θ 本就
    % 退化, 回退仅保 bias 门与单帧 WLS 降权行为). umu⊥ubar(样本均值⊥样本std, 高斯) → 仍无偏.
    wu_avg = consistent_slope_weights(umu, sbu);
    wv_avg = consistent_slope_weights(umv, sbv);
    k_x_avg = local_wls_slope(zc, ubar, wu_avg, cfg);
    k_y_avg = local_wls_slope(zc, vbar, wv_avg, cfg);
    if ~isfinite(k_x_avg) || ~isfinite(k_y_avg), continue; end
    k_x_1f = local_wls_slope(zc, u1, 1 ./ s1u .^ 2, cfg);
    k_y_1f = local_wls_slope(zc, v1, 1 ./ s1v .^ 2, cfg);
    Uwp_x = NaN; Uwp_y = NaN;   % within-phase 传播 U(θ) = 交付物 U(θ)
    if all(isfinite(umu)) && all(umu > 0)
        Uwp_x = opts.sens_um_per_pix * local_wls_slope_se(zc, umu, cfg);
    end
    if all(isfinite(umv)) && all(umv > 0)
        Uwp_y = opts.sens_um_per_pix * local_wls_slope_se(zc, umv, cfg);
    end
    ray_pat{end+1}    = recs_r(1).pattern;              %#ok<AGROW>
    ray_tx_avg(end+1) = opts.sens_um_per_pix * k_x_avg; %#ok<AGROW>
    ray_ty_avg(end+1) = opts.sens_um_per_pix * k_y_avg; %#ok<AGROW>
    ray_tx_1f(end+1)  = opts.sens_um_per_pix * k_x_1f;  %#ok<AGROW>
    ray_ty_1f(end+1)  = opts.sens_um_per_pix * k_y_1f;  %#ok<AGROW>
    ray_Uwp_x(end+1)  = Uwp_x;                          %#ok<AGROW>
    ray_Uwp_y(end+1)  = Uwp_y;                          %#ok<AGROW>
end

% 按 pattern 聚合
u_target = local_u_target(cfg);   % = U_raw_target_k2 / 2 (k=1 标准不确定度目标)
uniq_pat = unique(ray_pat);
per_pattern = repmat(make_empty_pattern_theta(), numel(uniq_pat), 1);   % 0 ray → 0×1 空
worst_abs_bias    = 0;   % gate: 跨 pattern/axis 最大 |bias_θ|
worst_kappa_theta = 0;   % gate: 跨 pattern/axis 最大 κ_θ
worst_u_alg       = 0;   % 报告: 最大 u_alg
unbiased_pass    = ~isempty(uniq_pat);
kappa_theta_pass = ~isempty(uniq_pat);
for ip = 1:numel(uniq_pat)
    pm = strcmp(ray_pat, uniq_pat{ip});
    txa = ray_tx_avg(pm);  tya = ray_ty_avg(pm);
    tx1 = ray_tx_1f(pm);   ty1 = ray_ty_1f(pm);
    Uwx = ray_Uwp_x(pm);   Uwy = ray_Uwp_y(pm);
    e = per_pattern(ip);
    e.pattern  = uniq_pat{ip};
    e.n_rays   = numel(txa);
    e.n_frames = n_frames_seen;
    e.rms_x_mrad        = sqrt(mean(tx1 .^ 2));   % 单帧参考
    e.rms_y_mrad        = sqrt(mean(ty1 .^ 2));
    e.rms_x_nframe_mrad = sqrt(mean(txa .^ 2));   % 帧平均 (含 bias)
    e.rms_y_nframe_mrad = sqrt(mean(tya .^ 2));
    e.bias_x_mrad  = mean(txa);        e.bias_y_mrad  = mean(tya);
    e.u_alg_x_mrad = local_std(txa);   e.u_alg_y_mrad = local_std(tya);
    e.U_wp_x_mrad  = local_nanmean(Uwx);  e.U_wp_y_mrad = local_nanmean(Uwy);
    e.kappa_theta_x = e.u_alg_x_mrad / max(eps, e.U_wp_x_mrad);
    e.kappa_theta_y = e.u_alg_y_mrad / max(eps, e.U_wp_y_mrad);
    e.mean_abs_mrad = mean(abs([txa, tya]));
    e.max_abs_mrad  = max(abs([txa, tya]));
    e.p95_abs_mrad  = local_quantile(abs([txa, tya]), 0.95);
    per_pattern(ip) = e;
    % PRIMARY 无偏门: |bias_θ| ≤ bias_frac·u_target
    bias_ax = max(abs(e.bias_x_mrad), abs(e.bias_y_mrad));
    worst_abs_bias = max(worst_abs_bias, bias_ax);
    if bias_ax > opts.bias_frac * u_target, unbiased_pass = false; end
    % PRIMARY 传播一致性门: κ_θ ≤ kappa_theta_max (U(θ) 不得严重低估真实 θ 散布)
    kt = max(e.kappa_theta_x, e.kappa_theta_y);
    if isfinite(kt)
        worst_kappa_theta = max(worst_kappa_theta, kt);
        if kt > opts.kappa_theta_max, kappa_theta_pass = false; end
    end
    worst_u_alg = max(worst_u_alg, max(e.u_alg_x_mrad, e.u_alg_y_mrad));
end
Nf = n_frames_seen;

% ============================================================
%  (2) chi2 自洽 (AUX, 非阻塞): per critical cell chi2_red = mean((e/σ_used)²)
%  注: κ=sqrt(mean(r²)) 的定义使 post-κ chi2_red≡1 (κ>1 时), 故此门对 κ>1 的 cell
%  是同义反复 (vacuous), 仅能抓 "σ_fit 过保守" (chi2<lo, κ=1 clamp) 的 cell. 仅报告.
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
%  汇总 verdict (PRIMARY = 无偏性 && θ 层传播一致性 κ_θ; chi2/coverage 为 AUX)
% ============================================================
acceptance_pass = unbiased_pass && kappa_theta_pass;
bias_gate = opts.bias_frac * u_target;
if acceptance_pass
    reason = sprintf(['PASS: 无偏 (worst |bias_θ|=%.4f ≤ %.4f mrad) + 传播一致 ', ...
        '(worst κ_θ=%.2f ≤ %.2f); u_alg(worst)=%.4f mrad → 预算判定见 Task 7'], ...
        worst_abs_bias, bias_gate, worst_kappa_theta, opts.kappa_theta_max, worst_u_alg);
elseif isempty(uniq_pat)
    reason = '无 ray 数据 (z 点不足或全部过滤); zero-slope 验收需 ≥3 个 z + 多帧';
else
    parts = {};
    if ~unbiased_pass
        parts{end+1} = sprintf('无偏 FAIL (worst |bias_θ|=%.4f > %.4f mrad)', ...
            worst_abs_bias, bias_gate); %#ok<AGROW>
    end
    if ~kappa_theta_pass
        parts{end+1} = sprintf(['传播一致 FAIL (worst κ_θ=%.2f > %.2f → U(θ) 低估真实 ', ...
            'θ 散布, 需 σ_model/查协方差)'], worst_kappa_theta, opts.kappa_theta_max); %#ok<AGROW>
    end
    reason = strjoin(parts, '; ');
end

verdict = struct( ...
    'acceptance_pass',      acceptance_pass, ...
    'unbiased_pass',        unbiased_pass, ...
    'kappa_theta_pass',     kappa_theta_pass, ...
    'chi2_sanity_pass',     chi2_pass, ...        % AUX (非阻塞; 见 §(2) 同义反复说明)
    'coverage_aux_pass',    coverage_aux_pass, ... % AUX (非阻塞)
    'worst_abs_bias_mrad',  worst_abs_bias, ...
    'bias_gate_mrad',       bias_gate, ...
    'worst_kappa_theta',    worst_kappa_theta, ...
    'kappa_theta_max',      opts.kappa_theta_max, ...
    'worst_u_alg_mrad',     worst_u_alg, ...       % 报告: 最大算法标准不确定度 → Task 7 预算
    'u_target_mrad',        u_target, ...
    'n_frame_avg',          Nf, ...
    'reason',               reason);

detail = struct( ...
    'per_pattern_theta', per_pattern, ...
    'per_cell_chi2',     per_cell_chi2, ...
    'per_cell_cov_aux',  per_cell_cov);

end


% =========================================================================
function opts = local_fill_opts(opts, cfg)
% PRIMARY 无偏门: |bias_θ| ≤ bias_frac·u_target (bias 须 ≤ 标准不确定度目标的 1/5,
%   方在合并预算里可忽略, RSS 贡献 <2%). u_target = U_raw_target_k2/2.
if ~isfield(opts, 'bias_frac'),    opts.bias_frac = 0.2; end
% PRIMARY 传播一致性门: κ_θ = u_alg/U_wp ≤ kappa_theta_max. κ_θ>1 = 单测量 U(θ) 低估
%   跨相位 θ 散布 (= θ 层 σ_model 因子). 默认 2.0 为宽松 sanity (κ_θ 主要作为 σ_model
%   量化报告, >2× 则裸协方差过不可靠). κ_θ 本身喂 Task 6 σ_model.
if ~isfield(opts, 'kappa_theta_max'), opts.kappa_theta_max = 2.0; end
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


function se = local_wls_slope_se(z, sigma, cfg) %#ok<INUSD>
% WLS 斜率标准误 SE(k) = sqrt(Var(k)), Var(k)=Sww/(Sww·Swzz−Swz²), 权重 w=1/σ².
% (= (XᵀWX)⁻¹ 的 (2,2) 元开方; 显式 2×2, 禁 inv). 退化/病态返回 NaN.
z = z(:); sigma = sigma(:);
good = isfinite(z) & isfinite(sigma) & (sigma > 0);
z = z(good); sigma = sigma(good);
if numel(z) < 3 || numel(unique(z)) < 2, se = NaN; return; end
w = 1 ./ sigma .^ 2;
Sww  = sum(w);  Swz = sum(w .* z);  Swzz = sum(w .* z .^ 2);
D = Sww * Swzz - Swz ^ 2;
if ~(D > 0), se = NaN; return; end
se = sqrt(Sww / D);
end


function w = consistent_slope_weights(um, sb)
% E5: 帧平均斜率与 U_wp 用一致权重. um=within-phase 每 z 均值不确定度(=帧std/√nfz):
%   全有限 → 1/um² (与 local_wls_slope_se(...,um) 同权重) → 纯噪声 κ_θ→1;
%   否则(单帧 um=NaN) → 回退 σ_used 权重 1/sb² (保 bias 门 + 单帧 WLS 降权行为).
% 注: 权重只影响相对加权(尺度无关), 不影响斜率无偏性; um⊥ubar(高斯样本 mean⊥std).
um = um(:); sb = sb(:);
if all(isfinite(um)) && all(um > 0)
    w = 1 ./ um .^ 2;
else
    w = 1 ./ sb .^ 2;
end
end


function s = local_std(x)
% 样本标准差 (N-1), 跨有限值; <2 个返回 NaN.
x = x(isfinite(x));
if numel(x) < 2, s = NaN; return; end
s = std(x, 0);
end


function m = local_nanmean(x)
x = x(isfinite(x));
if isempty(x), m = NaN; else, m = mean(x); end
end


function ut = local_u_target(cfg)
% k=1 标准不确定度目标 = U_raw_target_k2 / 2 (k=2 扩展 → 标准).
if isfield(cfg, 'U_raw_target_k2_mrad') && isfinite(cfg.U_raw_target_k2_mrad) ...
        && cfg.U_raw_target_k2_mrad > 0
    ut = cfg.U_raw_target_k2_mrad / 2;
else
    ut = 0.025;
end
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
    'bias_x_mrad', NaN, 'bias_y_mrad', NaN, ...
    'u_alg_x_mrad', NaN, 'u_alg_y_mrad', NaN, ...
    'U_wp_x_mrad', NaN, 'U_wp_y_mrad', NaN, ...
    'kappa_theta_x', NaN, 'kappa_theta_y', NaN, ...
    'mean_abs_mrad', NaN, 'max_abs_mrad', NaN, 'p95_abs_mrad', NaN);
end


function e = make_empty_chi2()
e = struct('pattern', '', 'z_mm', 0, 'chi2_red_u', NaN, 'chi2_red_v', NaN, 'ok', false);
end


function e = make_empty_cov_aux()
e = struct('pattern', '', 'z_mm', 0, ...
    'cov1_u', NaN, 'cov1_v', NaN, 'cov2_u', NaN, 'cov2_v', NaN, 'aux_ok', false);
end
