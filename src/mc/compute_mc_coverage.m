function coverage_table = compute_mc_coverage(records, opts)
% compute_mc_coverage  (Task 5B) MC records → per-(pattern, z) coverage 统计
%
% 用法:
%   coverage_table = compute_mc_coverage(records);
%   coverage_table = compute_mc_coverage(records, opts);
%
% 输入:
%   records  struct array, run_nominal_mc_matrix 输出 (字段见 make_mc_record_template)
%   opts     (可选) struct:
%     .min_n_seeds          每 cell 最小样本数 (默认 5); 不足时该 cell 字段 NaN +
%                            insufficient_samples=true
%     .include_low_obs      true → 把 low_observability=true 的 fit 算入 (默认 false)
%     .verbose              true → 打印 cell 进度 (默认 false)
%
% 输出  coverage_table  struct array [N_cells × 1], 每元素:
%   --- key (按 pattern, z 切片) ---
%   .pattern                  char
%   .z_mm                     double
%   --- 样本量 ---
%   .n_seeds_input            uint32, 进入 cell 的 record 数
%   .n_seeds_used             uint32, 通过 success + low_obs 过滤剩下的样本数
%   .n_seeds_dropped_error    uint32
%   .n_seeds_dropped_low_obs  uint32
%   .insufficient_samples     logical, n_seeds_used < opts.min_n_seeds
%   --- 误差统计 (用 e_u_pix, e_v_pix; sigma_used_u/v_pix) ---
%   .bias_u_pix, .bias_v_pix              mean(e)
%   .std_u_pix,  .std_v_pix               std(e, 0) (N-1 分母, 跨 frame)
%   .rmse_u_pix, .rmse_v_pix              sqrt(mean(e^2))
%   --- 标准化残差 r = e / sigma_used (HANDOFF §6.3) ---
%   .mean_sigma_used_u_pix    mean(sigma_used_u) — 报告诊断用
%   .mean_sigma_used_v_pix
%   .coverage_1sigma_u        P(|r_u| < 1)   理论 ≈ 0.683
%   .coverage_1sigma_v
%   .coverage_2sigma_u        P(|r_u| < 2)   理论 ≈ 0.954
%   .coverage_2sigma_v
%   .kappa_u                  max(1, sqrt(mean(r_u^2)))  Task 5C LUT 入此值
%   .kappa_v
%   --- 2D Mahalanobis ---
%   .mahal_method             'sample_cov' (sample Σ 派生) | 'sigma_used' (用 σ_used²
%                              做对角 Σ) | 'undefined' (低样本)
%   .coverage_95_ellipse      P(d² < 5.991)  理论 ≈ 0.95
%   --- 失败 / 兜底 ---
%   .low_obs_rate             n_dropped_low_obs / n_seeds_input
%   .error_rate               n_dropped_error  / n_seeds_input
%
% 公式 (HANDOFF §6.3):
%   coverage_1σ ∈ [0.63, 0.75]  工程允许范围
%   coverage_2σ ∈ [0.93, 0.98]
%
% 设计:
%   - 不做任何拟合, 纯 records 统计;
%   - 对 sigma_used = 0 / NaN / Inf 安全 (低 obs 路径过滤掉);
%   - 标准化残差对单维 (u/v) 各算一次, 不耦合;
%   - Mahalanobis 用 sample covariance 而非 sigma_used 派生协方差 — 更直接反映
%     真实误差分布, 不会因 sigma_used 失真而虚高;
%   - empty / 单样本 cell 不抛错, 而是写 NaN + insufficient_samples=true,
%     让上层 LUT 写出能决定保留还是 fallback.

if nargin < 2 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'min_n_seeds'),    opts.min_n_seeds    = 5;     end
if ~isfield(opts, 'include_low_obs'), opts.include_low_obs = false; end
if ~isfield(opts, 'verbose'),        opts.verbose        = false; end

assert(isstruct(records) && ~isempty(records), ...
    'compute_mc_coverage:bad_records', 'records 必须为非空 struct array');

% --- 按 (pattern, z_mm) 切片 ---
patterns_all = {records.pattern};
z_all        = [records.z_mm];
keys = arrayfun(@(k) sprintf('%s|%.6f', patterns_all{k}, z_all(k)), ...
    1:numel(records), 'UniformOutput', false);
[uniq_keys, ~, key_idx] = unique(keys);
N_cells = numel(uniq_keys);

coverage_table = repmat(make_empty_cov_entry(), N_cells, 1);

for c = 1:N_cells
    cell_mask = (key_idx == c);
    cell_recs = records(cell_mask);
    n_in = numel(cell_recs);

    entry = make_empty_cov_entry();
    entry.pattern          = cell_recs(1).pattern;
    entry.z_mm             = cell_recs(1).z_mm;
    entry.n_seeds_input    = uint32(n_in);

    % --- 过滤 ---
    success_mask = [cell_recs.success];
    low_obs_mask = [cell_recs.low_observability];
    if opts.include_low_obs
        keep_mask = success_mask;
    else
        keep_mask = success_mask & ~low_obs_mask;
    end
    n_drop_err     = sum(~success_mask);
    n_drop_low_obs = sum(success_mask & low_obs_mask);
    n_used         = sum(keep_mask);

    entry.n_seeds_used           = uint32(n_used);
    entry.n_seeds_dropped_error  = uint32(n_drop_err);
    entry.n_seeds_dropped_low_obs = uint32(n_drop_low_obs);
    entry.low_obs_rate = n_drop_low_obs / max(1, n_in);
    entry.error_rate   = n_drop_err     / max(1, n_in);

    if n_used < opts.min_n_seeds
        entry.insufficient_samples = true;
        coverage_table(c) = entry;
        if opts.verbose
            fprintf('  [%2d/%2d] %s z=%+.2f  n_used=%d < min=%d  INSUFFICIENT\n', ...
                c, N_cells, entry.pattern, entry.z_mm, n_used, opts.min_n_seeds);
        end
        continue;
    end

    kept = cell_recs(keep_mask);
    e_u = [kept.e_u_pix].';
    e_v = [kept.e_v_pix].';
    su  = [kept.sigma_used_u_pix].';
    sv  = [kept.sigma_used_v_pix].';

    % 再次防御: NaN/Inf 过滤
    finite_mask = isfinite(e_u) & isfinite(e_v) & isfinite(su) & isfinite(sv) ...
                & (su > 0) & (sv > 0);
    e_u = e_u(finite_mask);
    e_v = e_v(finite_mask);
    su  = su (finite_mask);
    sv  = sv (finite_mask);
    n_fin = numel(e_u);
    entry.n_seeds_used = uint32(n_fin);

    if n_fin < opts.min_n_seeds
        entry.insufficient_samples = true;
        coverage_table(c) = entry;
        continue;
    end

    % --- 误差统计 ---
    entry.bias_u_pix = mean(e_u);
    entry.bias_v_pix = mean(e_v);
    entry.std_u_pix  = std(e_u, 0);
    entry.std_v_pix  = std(e_v, 0);
    entry.rmse_u_pix = sqrt(mean(e_u .^ 2));
    entry.rmse_v_pix = sqrt(mean(e_v .^ 2));

    entry.mean_sigma_used_u_pix = mean(su);
    entry.mean_sigma_used_v_pix = mean(sv);

    % --- 标准化残差 ---
    r_u = e_u ./ su;
    r_v = e_v ./ sv;
    entry.coverage_1sigma_u = mean(abs(r_u) < 1);
    entry.coverage_1sigma_v = mean(abs(r_v) < 1);
    entry.coverage_2sigma_u = mean(abs(r_u) < 2);
    entry.coverage_2sigma_v = mean(abs(r_v) < 2);
    entry.kappa_u = max(1, sqrt(mean(r_u .^ 2)));
    entry.kappa_v = max(1, sqrt(mean(r_v .^ 2)));

    % --- 2D Mahalanobis (sample covariance) ---
    % d² = (e - μ)' Σ^-1 (e - μ); 用 sample Σ 派生.
    % 禁 inv(): 解 Σ x = (e - μ) via backslash, d² = (e - μ)' x.
    if n_fin >= 6   % 2D 至少要 6 点估 sample cov 才有意义
        E = [e_u, e_v];
        mu = mean(E, 1);
        Ec = E - mu;
        Sigma_sample = (Ec' * Ec) / (n_fin - 1);
        rc = rcond(Sigma_sample);
        if isfinite(rc) && rc > 1e-12
            % 单次 backslash 解 Σ Y = Ec', 然后 d² = sum(Ec .* Y', 2)
            Y = Sigma_sample \ Ec';
            d2 = sum(Ec .* Y', 2);
            entry.coverage_95_ellipse = mean(d2 < 5.991);   % χ²_2 95% 分位 = 5.991
            entry.mahal_method = 'sample_cov';
        else
            entry.coverage_95_ellipse = NaN;
            entry.mahal_method = 'ill_conditioned';
        end
    else
        entry.coverage_95_ellipse = NaN;
        entry.mahal_method = 'undefined';
    end

    coverage_table(c) = entry;

    if opts.verbose
        fprintf(['  [%2d/%2d] %s z=%+.2f  n=%3d  bias=(%+.3f, %+.3f)  ', ...
                 'cov1σ=(%.2f, %.2f)  κ=(%.2f, %.2f)\n'], ...
            c, N_cells, entry.pattern, entry.z_mm, n_fin, ...
            entry.bias_u_pix, entry.bias_v_pix, ...
            entry.coverage_1sigma_u, entry.coverage_1sigma_v, ...
            entry.kappa_u, entry.kappa_v);
    end
end

end


% =========================================================================
function e = make_empty_cov_entry()
% 固定字段集 + 顺序; insufficient 路径与正常路径返回相同字段.
e = struct( ...
    'pattern',                   '', ...
    'z_mm',                      0, ...
    'n_seeds_input',             uint32(0), ...
    'n_seeds_used',              uint32(0), ...
    'n_seeds_dropped_error',     uint32(0), ...
    'n_seeds_dropped_low_obs',   uint32(0), ...
    'insufficient_samples',      false, ...
    'bias_u_pix',                NaN, ...
    'bias_v_pix',                NaN, ...
    'std_u_pix',                 NaN, ...
    'std_v_pix',                 NaN, ...
    'rmse_u_pix',                NaN, ...
    'rmse_v_pix',                NaN, ...
    'mean_sigma_used_u_pix',     NaN, ...
    'mean_sigma_used_v_pix',     NaN, ...
    'coverage_1sigma_u',         NaN, ...
    'coverage_1sigma_v',         NaN, ...
    'coverage_2sigma_u',         NaN, ...
    'coverage_2sigma_v',         NaN, ...
    'kappa_u',                   NaN, ...
    'kappa_v',                   NaN, ...
    'mahal_method',              'undefined', ...
    'coverage_95_ellipse',       NaN, ...
    'low_obs_rate',              0, ...
    'error_rate',                0);
end
