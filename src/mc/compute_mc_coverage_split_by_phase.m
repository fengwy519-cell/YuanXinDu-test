function diag_table = compute_mc_coverage_split_by_phase(records, opts)
% compute_mc_coverage_split_by_phase  (Task 5D 诊断) per-(pattern, z, phase)
% coverage. 用于诊断"按 phase 切是否每片都高斯校准好",
% 区分 phase-bias 失配 vs 真的 σ_fit 不准.
%
% 用法:
%   diag_table = compute_mc_coverage_split_by_phase(records);
%   diag_table = compute_mc_coverage_split_by_phase(records, struct('verbose', true));
%
% 输入:
%   records  run_nominal_mc_matrix 输出
%   opts     (可选)
%     .min_n_seeds      每 (pattern,z,phase) 最小样本 (默认 5)
%     .include_low_obs  默认 false
%     .verbose          默认 false
%
% 输出 diag_table  struct array, 每元素 24 字段:
%   --- key ---
%   pattern, z_mm, phase_u_pix, phase_v_pix
%   --- 样本量 ---
%   n_seeds_used, n_seeds_dropped, insufficient_samples
%   --- 误差统计 (within 当前 phase) ---
%   bias_u/v_pix, std_u/v_pix, rmse_u/v_pix
%   mean_sigma_fit_u/v_pix          (取 σ_fit, 不是 σ_used)
%   --- coverage (用 σ_fit, 即裸 Hessian σ) ---
%   coverage_1sigma_u/v  = P(|e/σ_fit| < 1)
%   coverage_2sigma_u/v  = P(|e/σ_fit| < 2)
%   kappa_u/v            = max(1, sqrt(E[(e/σ_fit)²]))
%
% 设计意义:
%   每 phase 内只有"30 seeds × 随机噪声", phase-dependent bias 是常数 (不影响
%   within-phase 散布). 若 within-phase coverage_1σ_u ≈ 0.683 且 within-phase
%   κ ≈ 1, 证明 σ_fit (Hessian) 在 *单帧 / 单 phase* 是良好校准的; 拉总后
%   coverage 差是 *cross-phase 系统偏差* 引起 — 这种偏差用 σ_mc_floor (pooled
%   std) 处理是正确的, 不需要改 σ_fit. 反之若 within-phase 仍偏离, 说明
%   σ_fit 派生本身有问题.

if nargin < 2 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'min_n_seeds'),     opts.min_n_seeds     = 5;     end
if ~isfield(opts, 'include_low_obs'), opts.include_low_obs = false; end
if ~isfield(opts, 'verbose'),         opts.verbose         = false; end

assert(isstruct(records) && ~isempty(records), ...
    'compute_mc_coverage_split_by_phase:bad_records');

% 按 (pattern, z, phase_u, phase_v) 分组
patterns_all = {records.pattern};
z_all        = [records.z_mm];
ph_u_all     = [records.phase_u_pix];
ph_v_all     = [records.phase_v_pix];
keys = arrayfun(@(k) sprintf('%s|%.6f|%.4f|%.4f', ...
    patterns_all{k}, z_all(k), ph_u_all(k), ph_v_all(k)), ...
    1:numel(records), 'UniformOutput', false);
[uniq_keys, ~, key_idx] = unique(keys);
N_cells = numel(uniq_keys);

diag_table = repmat(make_empty_entry(), N_cells, 1);

for c = 1:N_cells
    cell_mask = (key_idx == c);
    cell_recs = records(cell_mask);
    e = make_empty_entry();
    e.pattern     = cell_recs(1).pattern;
    e.z_mm        = cell_recs(1).z_mm;
    e.phase_u_pix = cell_recs(1).phase_u_pix;
    e.phase_v_pix = cell_recs(1).phase_v_pix;

    success_mask = [cell_recs.success];
    low_obs_mask = [cell_recs.low_observability];
    keep_mask    = success_mask;
    if ~opts.include_low_obs
        keep_mask = keep_mask & ~low_obs_mask;
    end
    n_in   = numel(cell_recs);
    n_used = sum(keep_mask);
    e.n_seeds_used    = uint32(n_used);
    e.n_seeds_dropped = uint32(n_in - n_used);

    if n_used < opts.min_n_seeds
        e.insufficient_samples = true;
        diag_table(c) = e;
        continue;
    end

    kept = cell_recs(keep_mask);
    e_u = [kept.e_u_pix].';
    e_v = [kept.e_v_pix].';
    sf_u = [kept.sigma_fit_u_pix].';
    sf_v = [kept.sigma_fit_v_pix].';
    fin = isfinite(e_u) & isfinite(e_v) & isfinite(sf_u) & isfinite(sf_v) ...
        & (sf_u > 0) & (sf_v > 0);
    e_u = e_u(fin); e_v = e_v(fin); sf_u = sf_u(fin); sf_v = sf_v(fin);
    n_fin = numel(e_u);
    e.n_seeds_used = uint32(n_fin);
    if n_fin < opts.min_n_seeds
        e.insufficient_samples = true;
        diag_table(c) = e;
        continue;
    end

    e.bias_u_pix = mean(e_u);
    e.bias_v_pix = mean(e_v);
    e.std_u_pix  = std(e_u, 0);
    e.std_v_pix  = std(e_v, 0);
    e.rmse_u_pix = sqrt(mean(e_u.^2));
    e.rmse_v_pix = sqrt(mean(e_v.^2));
    e.mean_sigma_fit_u_pix = mean(sf_u);
    e.mean_sigma_fit_v_pix = mean(sf_v);

    r_u = e_u ./ sf_u;
    r_v = e_v ./ sf_v;
    e.coverage_1sigma_u = mean(abs(r_u) < 1);
    e.coverage_1sigma_v = mean(abs(r_v) < 1);
    e.coverage_2sigma_u = mean(abs(r_u) < 2);
    e.coverage_2sigma_v = mean(abs(r_v) < 2);
    e.kappa_u = max(1, sqrt(mean(r_u.^2)));
    e.kappa_v = max(1, sqrt(mean(r_v.^2)));

    diag_table(c) = e;

    if opts.verbose
        fprintf(['  %s z=%+.2f ph=%.2f  n=%2d  bias=(%+.4f,%+.4f) ', ...
                 'std=(%.4f,%.4f) cov1σ=(%.2f,%.2f) κ=(%.2f,%.2f)\n'], ...
            e.pattern, e.z_mm, e.phase_u_pix, n_fin, ...
            e.bias_u_pix, e.bias_v_pix, e.std_u_pix, e.std_v_pix, ...
            e.coverage_1sigma_u, e.coverage_1sigma_v, ...
            e.kappa_u, e.kappa_v);
    end
end

end


function e = make_empty_entry()
e = struct( ...
    'pattern',                   '', ...
    'z_mm',                      0, ...
    'phase_u_pix',               0, ...
    'phase_v_pix',               0, ...
    'n_seeds_used',              uint32(0), ...
    'n_seeds_dropped',           uint32(0), ...
    'insufficient_samples',      false, ...
    'bias_u_pix',                NaN, ...
    'bias_v_pix',                NaN, ...
    'std_u_pix',                 NaN, ...
    'std_v_pix',                 NaN, ...
    'rmse_u_pix',                NaN, ...
    'rmse_v_pix',                NaN, ...
    'mean_sigma_fit_u_pix',      NaN, ...
    'mean_sigma_fit_v_pix',      NaN, ...
    'coverage_1sigma_u',         NaN, ...
    'coverage_1sigma_v',         NaN, ...
    'coverage_2sigma_u',         NaN, ...
    'coverage_2sigma_v',         NaN, ...
    'kappa_u',                   NaN, ...
    'kappa_v',                   NaN);
end
