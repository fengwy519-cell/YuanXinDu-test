function [cls, reason] = classify_nominal_acceptance(cov_entry)
% classify_nominal_acceptance  (Task 5C) coverage cell → preliminary nominal class
%
% 用法:
%   [cls, reason] = classify_nominal_acceptance(coverage_table(k));
%
% 输入  cov_entry  compute_mc_coverage 单元素 struct
% 输出
%   cls      char, ∈ {'Pass', 'LowWeight', 'Reject', 'unknown'}
%   reason   char, LowWeight/Reject 的说明 (Pass 时 '')
%
% 分类规则 (HANDOFF §6.3 工程允许范围 [0.63, 0.75]):
%   Pass        两轴 cov_1sigma_u/v ∈ [0.63, 0.75]
%   LowWeight   两轴 ∈ [0.50, 0.85] 但任一不属 Pass 区
%   Reject      cov 出 [0.50, 0.85] 任一 / insufficient_samples / error_rate > 0.20
%   unknown     coverage 字段 NaN (低样本未触发 insufficient_flag)
%
% 设计:
%   Task 6 stress 后会拿这个做 acceptance 表种子, 然后在 stress 加严或放松.
%   现在 (Task 5C/5D) 是 nominal 视角, 只保证"理想模型下 σ_used 跟真实误差量级
%   匹配"; 不涵盖 PSF mismatch / background tilt 等扰动 (那些 Task 6 才有).
%
% 单一来源 (Task 5E): task5_nominal_mc 的 critical-cell 门已复用本函数判 'Pass',
%   不再各自硬编码阈值. Path B Step B 会把 PRIMARY 验收改为 chi2_red + 零斜率,
%   coverage 降为非阻塞辅助门并取消 0.75 上界 (见 TASK5_DIAGNOSIS_AND_PLAN.md §5).

if cov_entry.insufficient_samples
    cls = 'Reject';
    reason = sprintf('insufficient_samples (n_used=%u)', cov_entry.n_seeds_used);
    return;
end

if cov_entry.error_rate > 0.20
    cls = 'Reject';
    reason = sprintf('error_rate=%.2f > 0.20', cov_entry.error_rate);
    return;
end

c1u = cov_entry.coverage_1sigma_u;
c1v = cov_entry.coverage_1sigma_v;
if ~isfinite(c1u) || ~isfinite(c1v)
    cls = 'unknown';
    reason = 'coverage_1sigma non-finite';
    return;
end

in_pass = (c1u >= 0.63 && c1u <= 0.75 && c1v >= 0.63 && c1v <= 0.75);
in_lw   = (c1u >= 0.50 && c1u <= 0.85 && c1v >= 0.50 && c1v <= 0.85);

if in_pass
    cls = 'Pass';
    reason = '';
elseif in_lw
    cls = 'LowWeight';
    reason = sprintf('cov1sigma=(%.2f, %.2f) outside Pass [0.63, 0.75]', c1u, c1v);
else
    cls = 'Reject';
    reason = sprintf('cov1sigma=(%.2f, %.2f) outside LowWeight [0.50, 0.85]', c1u, c1v);
end

end
