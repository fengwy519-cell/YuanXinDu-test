function records = apply_lut_calibration_to_records(records, coverage_table, cfg)
% apply_lut_calibration_to_records  (Task 5D self-validation) 把 coverage_table 的
% 校准参数 (κ, σ_mc_floor=std_pix) 应用回 records.sigma_used_u/v.
%
% 用法:
%   records_cal = apply_lut_calibration_to_records(records, coverage_table, cfg);
%
% 目的:
%   compute_mc_coverage 第一遍跑出 κ_post per (pattern, z). 但 records 里
%   sigma_used_u/v 是 MC 跑时用的"裸"σ_fit (κ=1), 用它算的 coverage_1σ 不能
%   验收 — 验收要看"应用 LUT 后是否校准". 本函数把每条 record 按其 (pattern, z)
%   匹配 coverage_table cell, 重算 sigma_used = max(κ·σ_fit, σ_mc_floor, σ_floor).
%   再调 compute_mc_coverage(records_cal) → 得到 post-κ coverage,
%   这才是生产环境的真实 σ_used 校准.
%
% 输入:
%   records         run_nominal_mc_matrix / load 出来的扁平 struct array
%   coverage_table  compute_mc_coverage(records) 第一遍输出 (含 kappa_u/v, std_u/v)
%   cfg             用 cfg.sigma_floor_pix (数值安全下限)
%
% 输出:
%   records         原 struct array, 仅以下字段 mutated:
%     .sigma_used_u_pix         = max(kappa_u * sigma_fit_u, std_u, sigma_floor)
%     .sigma_used_v_pix         同
%     .kappa_u, .kappa_v        ← 更新为 coverage_table 给的 κ_post
%     .sigma_mc_floor_u_pix     ← 更新为 coverage_table 给的 sample std
%     .sigma_mc_floor_v_pix     同
%   不动: e_u/v, sigma_fit_u/v, u_fit/v_fit, ... (所有 truth/fit 字段不变)
%
% 跳过条件 (record 不变):
%   - .success = false
%   - .sigma_fit_u_pix 非 finite
%   - 找不到匹配的 coverage cell
%   - matched cell.insufficient_samples = true (κ 不可信)

assert(isstruct(records) && ~isempty(records), ...
    'apply_lut_calibration_to_records:bad_records');
assert(isstruct(coverage_table) && ~isempty(coverage_table), ...
    'apply_lut_calibration_to_records:bad_cov');

sigma_floor = 0;
if isfield(cfg, 'sigma_floor_pix'), sigma_floor = cfg.sigma_floor_pix; end

% 构 (pattern, z) → cov entry idx 查表
n_cov = numel(coverage_table);
cov_keys = cell(n_cov, 1);
for k = 1:n_cov
    cov_keys{k} = sprintf('%s|%.6f', coverage_table(k).pattern, coverage_table(k).z_mm);
end

n_rec = numel(records);
n_applied = 0;
n_skipped = 0;
for k = 1:n_rec
    if ~records(k).success || ~isfinite(records(k).sigma_fit_u_pix)
        n_skipped = n_skipped + 1;
        continue;
    end
    key = sprintf('%s|%.6f', records(k).pattern, records(k).z_mm);
    idx = find(strcmp(cov_keys, key), 1);
    if isempty(idx)
        n_skipped = n_skipped + 1;
        continue;
    end
    c = coverage_table(idx);
    if c.insufficient_samples
        n_skipped = n_skipped + 1;
        continue;
    end

    ku   = pick_finite(c.kappa_u,  1);
    kv   = pick_finite(c.kappa_v,  1);
    mc_u = pick_finite_nonneg(c.std_u_pix, 0);
    mc_v = pick_finite_nonneg(c.std_v_pix, 0);

    records(k).kappa_u              = ku;
    records(k).kappa_v              = kv;
    records(k).sigma_mc_floor_u_pix = mc_u;
    records(k).sigma_mc_floor_v_pix = mc_v;
    records(k).sigma_used_u_pix = max([ku * records(k).sigma_fit_u_pix, mc_u, sigma_floor]);
    records(k).sigma_used_v_pix = max([kv * records(k).sigma_fit_v_pix, mc_v, sigma_floor]);
    n_applied = n_applied + 1;
end

end


function v = pick_finite(x, default_v)
if isfinite(x), v = x; else, v = default_v; end
end


function v = pick_finite_nonneg(x, default_v)
if isfinite(x) && x >= 0, v = x; else, v = default_v; end
end
