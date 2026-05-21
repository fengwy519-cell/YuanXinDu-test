function summary = global_synth(all_fres, cfg)
% global_synth  聚合多 round 多 feature 的 fres, 输出 per_feature 与 verdict
%
% 用法:
%   summary = global_synth(all_fres, cfg);
%
% 输入:
%   all_fres   struct array, 每个元素来自 per_feature_round
%   cfg        来自 cfg_default
%
% 输出:
%   summary    struct, 含:
%     cfg_snapshot, timestamp, zones, test_mode_str
%     per_feature   struct array, 每个元素含:
%       zone_id_str, feature_id, n_rounds_used,
%       theta_x_med_mrad, theta_y_med_mrad, theta_raw_med_mrad,
%       u_rep_x_mrad, u_rep_y_mrad,
%       U (来自 compute_uncertainty_raw),
%       qc_pass, qc_reason
%     theta_raw_max_mrad, U_raw_k2_mrad, uncertainty_budget
%     verdict_mode_str ∈ {'PASS', 'FAIL_OR_DISPUTE', 'NO_VALID_FEATURE'}
%
% v0.1 简化:
%   - 单 zone, 单 feature, N_round=1 时, all_fres 通常只有 1 个元素
%   - 多 round 时按 (zone, feature) 分组, 按 x/y 分量分别 median, 重复性 = std(theta_rounds)
%   - 不确定度用第一个 valid round 的 fres 作代表

if isempty(all_fres)
    error('global_synth:empty_input', 'all_fres is empty');
end

summary = struct();
summary.cfg_snapshot = cfg;
summary.timestamp = datetime('now');
summary.test_mode_str = all_fres(1).test_mode_str;

% 收集 zone 列表
zones_list = cell(numel(all_fres), 1);
for i = 1:numel(all_fres)
    zones_list{i} = all_fres(i).zone_id_str;
end
summary.zones = unique(zones_list);

% 按 (zone_id, feature_id) 分组
keys = cell(numel(all_fres), 1);
for i = 1:numel(all_fres)
    keys{i} = sprintf('%s_f%d', all_fres(i).zone_id_str, all_fres(i).feature_id);
end
[unique_keys, ~, ic] = unique(keys);

% 用 struct array 累积
per_feature = repmat(empty_pf(), 0, 0);

for k = 1:numel(unique_keys)
    idx_in_group = find(ic == k);
    fres_group = all_fres(idx_in_group);

    % 删除 qc fail
    qc_ok = false(numel(fres_group), 1);
    for i = 1:numel(fres_group)
        qc_ok(i) = logical(fres_group(i).qc_pass);
    end
    fres_kept = fres_group(qc_ok);

    if isempty(fres_kept)
        pf = empty_pf();
        pf.zone_id_str = fres_group(1).zone_id_str;
        pf.feature_id  = fres_group(1).feature_id;
        pf.qc_pass     = false;
        pf.qc_reason   = 'all_rounds_qc_fail';
        per_feature(end+1) = pf; %#ok<AGROW>
        continue;
    end

    % 提取 theta_x, theta_y 列
    theta_x_list = zeros(numel(fres_kept), 1);
    theta_y_list = zeros(numel(fres_kept), 1);
    for i = 1:numel(fres_kept)
        theta_x_list(i) = fres_kept(i).theta_x_raw_mrad;
        theta_y_list(i) = fres_kept(i).theta_y_raw_mrad;
    end

    pf = empty_pf();
    pf.zone_id_str       = fres_kept(1).zone_id_str;
    pf.feature_id        = fres_kept(1).feature_id;
    pf.n_rounds_used     = numel(fres_kept);
    pf.theta_x_med_mrad  = median(theta_x_list, 'omitnan');
    pf.theta_y_med_mrad  = median(theta_y_list, 'omitnan');
    pf.theta_raw_med_mrad = hypot(pf.theta_x_med_mrad, pf.theta_y_med_mrad);

    % 重复性 (v0.1 N_round=1 时 = 0)
    if numel(fres_kept) >= 2
        pf.u_rep_x_mrad = std(theta_x_list, 'omitnan');
        pf.u_rep_y_mrad = std(theta_y_list, 'omitnan');
    else
        pf.u_rep_x_mrad = 0;
        pf.u_rep_y_mrad = 0;
    end

    % 不确定度: 用第一个 valid round 的 fres 作代表 (v0.1 简化)
    pf.U = compute_uncertainty_raw(fres_kept(1), cfg, ...
        pf.u_rep_x_mrad, pf.u_rep_y_mrad);

    pf.qc_pass   = true;
    pf.qc_reason = 'ok';

    per_feature(end+1) = pf; %#ok<AGROW>
end

summary.per_feature = per_feature;

% --- 找 theta_raw_max + verdict ---
if isempty(per_feature)
    summary.theta_raw_max_mrad = NaN;
    summary.U_raw_k2_mrad      = NaN;
    summary.uncertainty_budget = struct();
    summary.verdict_mode_str   = 'NO_VALID_FEATURE';
    return;
end

theta_meds = zeros(numel(per_feature), 1);
qc_ok      = false(numel(per_feature), 1);
for i = 1:numel(per_feature)
    theta_meds(i) = per_feature(i).theta_raw_med_mrad;
    qc_ok(i)      = logical(per_feature(i).qc_pass);
end

if ~any(qc_ok)
    summary.theta_raw_max_mrad = NaN;
    summary.U_raw_k2_mrad      = NaN;
    summary.uncertainty_budget = struct();
    summary.verdict_mode_str   = 'NO_VALID_FEATURE';
    return;
end

valid_idx = find(qc_ok);
[theta_max, rel_idx] = max(theta_meds(valid_idx));
idx_global_max = valid_idx(rel_idx);

summary.theta_raw_max_mrad = theta_max;
summary.U_raw_k2_mrad      = per_feature(idx_global_max).U.U_raw_k2_mrad;
summary.uncertainty_budget = per_feature(idx_global_max).U;

% verdict 判定: 用 "θ_max + U_k2 ≤ θ_spec" 作为保守的合格判据
% (扩展不确定度 k=2 对应约 95% 包含概率, 故落到 spec 内才算确定合格).
% 用 if/else, 不用三元.
if summary.theta_raw_max_mrad + summary.U_raw_k2_mrad <= cfg.theta_spec_mrad
    summary.verdict_mode_str = 'PASS';
else
    summary.verdict_mode_str = 'FAIL_OR_DISPUTE';
end

end


% =========================================
function pf = empty_pf()
% 返回 per_feature 元素的空结构 (所有字段)
pf = struct( ...
    'zone_id_str',        '', ...
    'feature_id',         0, ...
    'n_rounds_used',      0, ...
    'theta_x_med_mrad',   NaN, ...
    'theta_y_med_mrad',   NaN, ...
    'theta_raw_med_mrad', NaN, ...
    'u_rep_x_mrad',       NaN, ...
    'u_rep_y_mrad',       NaN, ...
    'U',                  struct(), ...
    'qc_pass',            false, ...
    'qc_reason',          '');
end
