function diag = task5_diagnose(records_path)
% task5_diagnose  (Task 5D 诊断) phase-split coverage 诊断
%
% 用法 (MATLAB 项目根目录):
%   task5_diagnose('output/mc_nominal/records_<时间戳>.mat');
%
% 目的:
%   task5_nominal_mc 跑出 post-κ coverage 偏离 [0.63, 0.75] (常见情形:
%   A3/A4 ≈ 0.5, B3 ≈ 0.8) 时, 用本工具诊断是 cross-phase bias 引起还是
%   σ_fit 本身不准.
%
% 步骤:
%   1. load records_path
%   2. 按 (pattern, z, phase) 切, 每 cell 30 samples
%   3. 打印 per-phase per-(pattern,z) bias / std / cov_1σ / κ
%   4. 总结诊断结论:
%      - 若 within-phase cov_1σ ≈ 0.683 across phases →
%          "σ_fit (Hessian) 在单帧/单 phase 良好校准. cross-phase bias 用
%           σ_mc_floor=std_pooled 处理是正确的."
%      - 若 within-phase 仍偏离 → "σ_fit 派生有问题, 回 Task 4 检查 Jacobian"
%
% 输出:
%   diag  struct array (compute_mc_coverage_split_by_phase 输出)

assert(ischar(records_path) || (isstring(records_path) && isscalar(records_path)), ...
    'task5_diagnose:bad_path', 'records_path must be char/string');
records_path = char(records_path);

% 路径
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = pwd; else, proj_root = fileparts(this_file); end
addpath(fullfile(proj_root, 'cfg'));
addpath(genpath(fullfile(proj_root, 'src')));

assert(exist(records_path, 'file') == 2, ...
    'task5_diagnose:no_file', 'records file not found: %s', records_path);

S = load(records_path, 'records', 'summary');
records = S.records;
fprintf('\n');
fprintf('================================================================\n');
fprintf('  Task 5D phase-split diagnostic\n');
fprintf('================================================================\n');
fprintf('  records: %s\n', records_path);
fprintf('  N_records = %d\n', numel(records));
fprintf('================================================================\n\n');

% per-phase 切
diag = compute_mc_coverage_split_by_phase(records);

% 打印按 (pattern, z) 分组的 per-phase 对比
fprintf('Per-(pattern, z) breakdown across phases:\n');
fprintf('  对每个 (pattern, z), 列出 3 个 phase 各自的 bias/std/cov1σ.\n');
fprintf('  如果 within-phase cov1σ 都接近 0.683 但 bias 在 phases 间显著不同\n');
fprintf('  → bimodality 来自 phase-bias, σ_fit 本身没问题.\n\n');

% 唯一 (pattern, z) 集合
group_keys = arrayfun(@(d) sprintf('%s|%.4f', d.pattern, d.z_mm), diag, ...
    'UniformOutput', false);
[uniq_grp, ~, grp_idx] = unique(group_keys);

% 跨 phase 统计 (per pat × z): bias 跨 phase 散布, max within-phase cov
n_grp = numel(uniq_grp);
group_summary = repmat(struct( ...
    'pattern', '', 'z_mm', 0, ...
    'phase_bias_spread_u', NaN, 'phase_bias_spread_v', NaN, ...
    'min_within_phase_cov_u', NaN, 'max_within_phase_cov_u', NaN, ...
    'min_within_phase_cov_v', NaN, 'max_within_phase_cov_v', NaN, ...
    'mean_within_phase_kappa_u', NaN, 'mean_within_phase_kappa_v', NaN, ...
    'pooled_std_u', NaN, 'pooled_std_v', NaN), n_grp, 1);

% per-(pat, z) summary
n_pass_within_phase_grp = 0;

fprintf('%-3s %+5s %6s %5s   %+8s %+8s   %6s %6s   %6s %6s   %5s %5s\n', ...
    'pat', 'z', 'phase', 'n', 'bias_u', 'bias_v', ...
    'std_u', 'std_v', 'cov1u', 'cov1v', 'κu', 'κv');
fprintf('--------------------------------------------------------------------------\n');

for g = 1:n_grp
    mask = (grp_idx == g);
    rows = diag(mask);
    % 按 phase_u_pix 排序
    [~, ord] = sort([rows.phase_u_pix]);
    rows = rows(ord);

    pat = rows(1).pattern;
    z = rows(1).z_mm;
    group_summary(g).pattern = pat;
    group_summary(g).z_mm = z;
    group_summary(g).phase_bias_spread_u = max([rows.bias_u_pix]) - min([rows.bias_u_pix]);
    group_summary(g).phase_bias_spread_v = max([rows.bias_v_pix]) - min([rows.bias_v_pix]);
    group_summary(g).min_within_phase_cov_u = min([rows.coverage_1sigma_u]);
    group_summary(g).max_within_phase_cov_u = max([rows.coverage_1sigma_u]);
    group_summary(g).min_within_phase_cov_v = min([rows.coverage_1sigma_v]);
    group_summary(g).max_within_phase_cov_v = max([rows.coverage_1sigma_v]);
    group_summary(g).mean_within_phase_kappa_u = mean([rows.kappa_u]);
    group_summary(g).mean_within_phase_kappa_v = mean([rows.kappa_v]);

    % pooled std (from records, for cross-validation)
    pool_mask = strcmp({records.pattern}, pat) & (abs([records.z_mm] - z) < 1e-9) ...
              & [records.success];
    pool_recs = records(pool_mask);
    if ~isempty(pool_recs)
        group_summary(g).pooled_std_u = std([pool_recs.e_u_pix], 0);
        group_summary(g).pooled_std_v = std([pool_recs.e_v_pix], 0);
    end

    % 若所有 within-phase cov ∈ [0.63, 0.75] 视为 within-phase OK
    cov_us = [rows.coverage_1sigma_u];
    cov_vs = [rows.coverage_1sigma_v];
    if all(cov_us >= 0.55 & cov_us <= 0.80) && all(cov_vs >= 0.55 & cov_vs <= 0.80)
        n_pass_within_phase_grp = n_pass_within_phase_grp + 1;
    end

    for r = 1:numel(rows)
        e = rows(r);
        fprintf('%-3s %+5.2f %6.2f %5u   %+8.4f %+8.4f   %6.4f %6.4f   %6.3f %6.3f   %5.2f %5.2f\n', ...
            e.pattern, e.z_mm, e.phase_u_pix, e.n_seeds_used, ...
            e.bias_u_pix, e.bias_v_pix, ...
            e.std_u_pix, e.std_v_pix, ...
            e.coverage_1sigma_u, e.coverage_1sigma_v, ...
            e.kappa_u, e.kappa_v);
    end
    fprintf('\n');
end

% 总结诊断
fprintf('================================================================\n');
fprintf('  诊断总结\n');
fprintf('================================================================\n\n');

fprintf('  (pattern, z) 数: %d\n', n_grp);
fprintf('  within-phase cov_1σ 大致校准的 (in [0.55, 0.80]): %d/%d\n', ...
    n_pass_within_phase_grp, n_grp);

% 找 phase-bias spread 最大的 cell, 看是否 >> within-phase std
fprintf('\n  Phase-bias spread vs within-phase std (诊断 bimodality 来源):\n');
fprintf('  %-3s %+5s   %12s %12s   %12s %12s   %6s %6s\n', ...
    'pat', 'z', 'bias_spread_u', 'bias_spread_v', ...
    'mean_std_u', 'mean_std_v', 'rat_u', 'rat_v');
fprintf('  ----------------------------------------------------------------\n');
for g = 1:n_grp
    s = group_summary(g);
    mask = (grp_idx == g);
    rows = diag(mask);
    mean_std_u = mean([rows.std_u_pix]);
    mean_std_v = mean([rows.std_v_pix]);
    rat_u = s.phase_bias_spread_u / max(eps, mean_std_u);
    rat_v = s.phase_bias_spread_v / max(eps, mean_std_v);
    fprintf('  %-3s %+5.2f   %12.5f %12.5f   %12.5f %12.5f   %6.2f %6.2f\n', ...
        s.pattern, s.z_mm, ...
        s.phase_bias_spread_u, s.phase_bias_spread_v, ...
        mean_std_u, mean_std_v, rat_u, rat_v);
end

fprintf('\n');
fprintf('  解读:\n');
fprintf('  - rat_u = phase_bias_spread / mean_within_phase_std\n');
fprintf('  - rat >> 1: phase-bias 主导 (bimodal/trimodal 来源)\n');
fprintf('  - rat ≈ 1 或 < 1: within-phase scatter 占主导, 分布近似高斯\n\n');

fprintf('================================================================\n\n');

end
