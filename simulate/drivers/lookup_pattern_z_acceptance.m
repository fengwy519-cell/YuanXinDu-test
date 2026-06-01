function [cls, reason] = lookup_pattern_z_acceptance(pattern_name, z_mm, cfg)
% lookup_pattern_z_acceptance  (Task 7) pattern×z 验收分类: 'Pass' | 'LowWeight' | 'Reject'
%
% 透明的 cfg 驱动规则 (取代已退役的 LUT/coverage 机器; σ_model≈0, A4 已弃用):
%   Reject    : pattern ∈ cfg.acceptance_reject_patterns
%   LowWeight : pattern ∈ cfg.acceptance_lowweight_patterns 且 |z| ≥ cfg.acceptance_lowweight_abs_z_mm
%   Pass      : 其余
%
% 调用方 (run_pattern_telecentricity, 仅 cfg.use_pattern_z_acceptance=true 时):
%   Reject    → 该 z 不进 WLS;
%   LowWeight → σ_wls ×= cfg.lowweight_sigma_multiplier (降权)。
%
% 输入: pattern_name (char, 'A1'..'B5'), z_mm (scalar), cfg
% 输出: cls (char), reason (char, 供报告/诊断)

pattern_name = char(pattern_name);

if ismember(pattern_name, cfg.acceptance_reject_patterns)
    cls = 'Reject';
    reason = sprintf('reject_pattern:%s', pattern_name);
    return;
end

if ismember(pattern_name, cfg.acceptance_lowweight_patterns) ...
        && abs(z_mm) >= cfg.acceptance_lowweight_abs_z_mm
    cls = 'LowWeight';
    reason = sprintf('lowweight:|z|=%.2f>=%.2f', abs(z_mm), cfg.acceptance_lowweight_abs_z_mm);
    return;
end

cls = 'Pass';
reason = 'ok';
end
