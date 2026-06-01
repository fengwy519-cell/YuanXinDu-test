function [summary_struct, md_text] = write_chinese_report(payload, output_dir, cfg)
% write_chinese_report  (Task 1D) 写中文版 summary_ch.json + report_ch.md
%
% 用法:
%   [s, md] = write_chinese_report(res, output_dir, cfg);            % per-pattern
%   [s, md] = write_chinese_report({res1, res2, ...}, dir, cfg);     % run-root
%
% 设计:
%   - summary_ch.json 字段名保持英文 (机器可读), 添加中文 description_ch / note;
%   - report_ch.md 是人类阅读的中文叙述报告 (概述 / 真值 / 反算 / 误差 /
%     不确定度 / 解读 / 算法 QC).
%   - 写到 output_dir/summary_ch.json 和 output_dir/report_ch.md.
%
% 输入:
%   payload     struct (单 res) → per-pattern; cell {res1,...} → run-root
%   output_dir  char, 输出目录 (上层确保已存在)
%   cfg         struct, 用 cfg.report_mode + cfg.theta_spec_mrad
%
% 输出:
%   summary_struct  写入 summary_ch.json 的同款 struct
%   md_text         写入 report_ch.md 的字符串

if ~ischar(output_dir) || isempty(output_dir)
    error('write_chinese_report:invalid', 'output_dir must be non-empty char');
end
if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end

% --- 1. summary_ch.json: 沿用 write_summary_json 结构 + 加中文字段 ---
if iscell(payload)
    is_run_root = true;
    summary_struct = build_run_root_ch(payload, cfg);
elseif isstruct(payload)
    is_run_root = false;
    summary_struct = build_per_pattern_ch(payload, cfg);
else
    error('write_chinese_report:invalid', ...
        'payload must be a res struct or cell array');
end

json_path = fullfile(output_dir, 'summary_ch.json');
try
    json_str = jsonencode(summary_struct, 'PrettyPrint', true);
catch
    json_str = jsonencode(summary_struct);
end
fid = fopen(json_path, 'w');
if fid < 0
    error('write_chinese_report:io', 'cannot open %s', json_path);
end
fprintf(fid, '%s', json_str);
fclose(fid);

% --- 2. report_ch.md: 叙述报告 ---
if is_run_root
    md_text = build_run_root_md(payload, cfg);
else
    md_text = build_per_pattern_md(payload, cfg);
end
md_path = fullfile(output_dir, 'report_ch.md');
fid = fopen(md_path, 'w');
if fid < 0
    error('write_chinese_report:io', 'cannot open %s', md_path);
end
fprintf(fid, '%s', md_text);
fclose(fid);

end


% ==========================================================
function s = build_per_pattern_ch(res, cfg)
% per-pattern summary_ch.json 结构
s = struct();
s.mode                  = cfg.report_mode;
s.description_ch        = sprintf('远心度仿真算法单 pattern (%s) 反算结果摘要', ...
                                   safe_get_str(res, 'pattern_name', '未知'));
s.pattern_name          = safe_get_str(res, 'pattern_name', '');

has_fres = isfield(res, 'all_fres') && ~isempty(res.all_fres);
if has_fres
    f1 = res.all_fres(1);
else
    f1 = struct();
end

s.has_truth = isfield(f1, 'has_truth') && f1.has_truth;

% algorithm_qc
s.algorithm_qc = struct();
s.algorithm_qc.description_ch = ['算法层 QC 判定. Task 1 阶段是 legacy 别名,', ...
    ' Task 5/6/7 后会接入 coverage/zero_slope/recovery 真实判据.'];
s.algorithm_qc.algorithm_qc_pass  = ...
    isfield(f1, 'algorithm_qc_pass') && logical(f1.algorithm_qc_pass);
s.algorithm_qc.algorithm_qc_stage = safe_get_str(f1, 'algorithm_qc_stage', 'legacy_alias');
s.algorithm_qc.centroid_uncertainty_qc_pass    = NaN;
s.algorithm_qc.coverage_qc_pass                = NaN;
s.algorithm_qc.bias_qc_pass                    = NaN;
s.algorithm_qc.zero_slope_qc_pass              = NaN;
s.algorithm_qc.telecentricity_recovery_qc_pass = NaN;

if strcmp(cfg.report_mode, 'simulation')
    s.truth = struct( ...
        'description_ch',  '仿真注入的真值 (从 zres 等权 WLS 反求得到)', ...
        'theta_x_mrad',     get_or_nan(f1, 'theta_x_truth_mrad'), ...
        'theta_y_mrad',     get_or_nan(f1, 'theta_y_truth_mrad'), ...
        'theta_total_mrad', get_or_nan(f1, 'theta_truth_mrad'), ...
        'source',           safe_get_str(f1, 'theta_truth_source', 'none'));
    s.error = struct( ...
        'description_ch',  '反算误差 = fit - truth', ...
        'theta_x_mrad',     get_or_nan(f1, 'err_theta_x_mrad'), ...
        'theta_y_mrad',     get_or_nan(f1, 'err_theta_y_mrad'), ...
        'theta_total_mrad', get_or_nan(f1, 'err_theta_mrad'));
end

s.fit = struct( ...
    'description_ch',  '算法反算的远心度', ...
    'theta_x_mrad',     get_or_nan(f1, 'theta_x_fit_mrad', 'theta_x_raw_mrad'), ...
    'theta_y_mrad',     get_or_nan(f1, 'theta_y_fit_mrad', 'theta_y_raw_mrad'), ...
    'theta_total_mrad', get_or_nan(f1, 'theta_fit_mrad',   'theta_raw_mrad'));

s.uncertainty = struct();
s.uncertainty.description_ch = ['Task 1: centroid/wls 同源 (由 u_kx*sens 派生),', ...
    ' model/total_k2 待 Task 6/7 填'];
s.uncertainty.U_theta_x_centroid_mrad = get_or_nan(f1, 'U_theta_x_centroid_mrad');
s.uncertainty.U_theta_y_centroid_mrad = get_or_nan(f1, 'U_theta_y_centroid_mrad');
s.uncertainty.U_theta_x_model_mrad    = get_or_nan(f1, 'U_theta_x_model_mrad');
s.uncertainty.U_theta_y_model_mrad    = get_or_nan(f1, 'U_theta_y_model_mrad');
s.uncertainty.U_theta_x_wls_mrad      = get_or_nan(f1, 'U_theta_x_wls_mrad');
s.uncertainty.U_theta_y_wls_mrad      = get_or_nan(f1, 'U_theta_y_wls_mrad');
s.uncertainty.U_theta_x_total_k2_mrad = get_or_nan(f1, 'U_theta_x_total_k2_mrad');
s.uncertainty.U_theta_y_total_k2_mrad = get_or_nan(f1, 'U_theta_y_total_k2_mrad');
s.uncertainty.stage = 'legacy_alias';

s.legacy_or_measurement_verdict = struct();
s.legacy_or_measurement_verdict.value = safe_get_str(res, 'verdict_str', '');
if strcmp(cfg.report_mode, 'simulation')
    s.legacy_or_measurement_verdict.note = ...
        ['仿真模式: 此 verdict 为算法层 QC 结果, 不是实测最终判定.', ...
         ' verdict_str 字段值仅为向后兼容保留.'];
else
    s.legacy_or_measurement_verdict.note = ...
        '实测模式: verdict 由 (theta + U_k2) 与规格阈值 theta_spec 比较得出.';
end
end


% ==========================================================
function s = build_run_root_ch(results, cfg)
s = struct();
s.mode = cfg.report_mode;
s.description_ch = '远心度仿真多 pattern 汇总 (run-root)';

n = numel(results);
pattern_list = cell(1, n);
for k = 1:n
    pattern_list{k} = safe_get_str(results{k}, 'pattern_name', '');
end
s.pattern_list = pattern_list;
s.n_patterns   = n;

if n >= 1 && isstruct(results{1}) && isfield(results{1}, 'truth')
    t = results{1}.truth;
    s.truth = struct();
    s.truth.description_ch          = '所有 pattern 共享的注入真值 (object-side)';
    s.truth.theta_x_obj_truth_mrad  = safe_get_num(t, 'theta_x_obj_truth_mrad');
    s.truth.theta_y_obj_truth_mrad  = safe_get_num(t, 'theta_y_obj_truth_mrad');
    s.truth.stage_apparent_x_mrad   = safe_get_num(t, 'stage_apparent_x_mrad');
    s.truth.stage_apparent_y_mrad   = safe_get_num(t, 'stage_apparent_y_mrad');
end

s.per_pattern = struct();
for k = 1:n
    pname = pattern_list{k};
    if isempty(pname), continue; end
    s.per_pattern.(pname) = build_per_pattern_ch(results{k}, cfg);
end
end


% ==========================================================
function md = build_per_pattern_md(res, cfg)
% per-pattern 中文叙述报告
pname = safe_get_str(res, 'pattern_name', '未知');
has_fres = isfield(res, 'all_fres') && ~isempty(res.all_fres);
if has_fres, f1 = res.all_fres(1); else, f1 = struct(); end

lines = {};
lines{end+1} = sprintf('# 远心度仿真算法报告 - Pattern %s', pname);
lines{end+1} = '';
lines{end+1} = sprintf('生成时间: %s', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
lines{end+1} = sprintf('模式: %s', cfg.report_mode);
lines{end+1} = '';

lines{end+1} = '## 概述';
lines{end+1} = '';
if strcmp(cfg.report_mode, 'simulation')
    lines{end+1} = '本报告基于**仿真模式**, 真值已知, 算法 QC 反映拟合算法在已知 truth 下的恢复能力.';
    lines{end+1} = '注: 本报告中的 PASS/FAIL 是**算法层 QC**, 不等价于实测最终判定.';
else
    lines{end+1} = '本报告基于**实测模式**, 无真值, verdict 由 (theta + U_k2) 与规格阈值比较得出.';
end
lines{end+1} = '';

algo_pass = isfield(f1, 'algorithm_qc_pass') && logical(f1.algorithm_qc_pass);
lines{end+1} = sprintf('- Pattern: **%s**', pname);
lines{end+1} = sprintf('- 算法 QC: **%s**', ternary_ch(algo_pass, 'PASS', 'FAIL'));
lines{end+1} = sprintf('- 算法 QC 阶段: `%s`', safe_get_str(f1, 'algorithm_qc_stage', 'legacy_alias'));
lines{end+1} = sprintf('- 含真值: %s', ternary_ch(isfield(f1, 'has_truth') && f1.has_truth, '是', '否'));
lines{end+1} = '';

if strcmp(cfg.report_mode, 'simulation') && isfield(f1, 'has_truth') && f1.has_truth
    lines{end+1} = '## 注入真值';
    lines{end+1} = '';
    lines{end+1} = sprintf('- θ_x_truth   = %s mrad', fmt_num(get_or_nan(f1, 'theta_x_truth_mrad')));
    lines{end+1} = sprintf('- θ_y_truth   = %s mrad', fmt_num(get_or_nan(f1, 'theta_y_truth_mrad')));
    lines{end+1} = sprintf('- |θ|_truth   = %s mrad', fmt_num(get_or_nan(f1, 'theta_truth_mrad')));
    lines{end+1} = sprintf('- 真值来源: `%s`', safe_get_str(f1, 'theta_truth_source', 'none'));
    lines{end+1} = '';
end

lines{end+1} = '## 算法反算';
lines{end+1} = '';
lines{end+1} = sprintf('- θ_x_fit     = %s mrad', fmt_num(get_or_nan(f1, 'theta_x_fit_mrad', 'theta_x_raw_mrad')));
lines{end+1} = sprintf('- θ_y_fit     = %s mrad', fmt_num(get_or_nan(f1, 'theta_y_fit_mrad', 'theta_y_raw_mrad')));
lines{end+1} = sprintf('- |θ|_fit     = %s mrad', fmt_num(get_or_nan(f1, 'theta_fit_mrad', 'theta_raw_mrad')));
lines{end+1} = '';

if strcmp(cfg.report_mode, 'simulation') && isfield(f1, 'has_truth') && f1.has_truth
    lines{end+1} = '## 反算误差';
    lines{end+1} = '';
    err_x = get_or_nan(f1, 'err_theta_x_mrad');
    err_y = get_or_nan(f1, 'err_theta_y_mrad');
    err_t = get_or_nan(f1, 'err_theta_mrad');
    lines{end+1} = sprintf('- Δθ_x = θ_x_fit - θ_x_truth = %s mrad', fmt_num(err_x));
    lines{end+1} = sprintf('- Δθ_y = θ_y_fit - θ_y_truth = %s mrad', fmt_num(err_y));
    lines{end+1} = sprintf('- Δ|θ| = |θ|_fit - |θ|_truth = %s mrad', fmt_num(err_t));
    lines{end+1} = '';
end

lines{end+1} = '## 不确定度预算';
lines{end+1} = '';
lines{end+1} = '| 分量 | x 方向 (mrad) | y 方向 (mrad) | 状态 / 说明 |';
lines{end+1} = '|---|---|---|---|';
lines{end+1} = sprintf('| U_centroid (k=1) | %s | %s | ✓ 已计算 (由 u_k × sens 派生, 含 chi2_red WLS scaling) |', ...
    fmt_num(get_or_nan(f1, 'U_theta_x_centroid_mrad')), ...
    fmt_num(get_or_nan(f1, 'U_theta_y_centroid_mrad')));
lines{end+1} = sprintf('| U_model    (k=1) | %s | %s | ⏳ **待 Task 6** (stress simulation + LUT 后填) |', ...
    fmt_num_pending(get_or_nan(f1, 'U_theta_x_model_mrad')), ...
    fmt_num_pending(get_or_nan(f1, 'U_theta_y_model_mrad')));
lines{end+1} = sprintf('| U_wls      (k=1) | %s | %s | ✓ 已计算 (Task 1 阶段 = U_centroid, Task 4+ 后分离) |', ...
    fmt_num(get_or_nan(f1, 'U_theta_x_wls_mrad')), ...
    fmt_num(get_or_nan(f1, 'U_theta_y_wls_mrad')));
lines{end+1} = sprintf('| U_total_k2 (k=2) | %s | %s | ⏳ **待 Task 7** (合成所有分量得到最终 k=2 不确定度) |', ...
    fmt_num_pending(get_or_nan(f1, 'U_theta_x_total_k2_mrad')), ...
    fmt_num_pending(get_or_nan(f1, 'U_theta_y_total_k2_mrad')));
lines{end+1} = '';

if strcmp(cfg.report_mode, 'simulation') && isfield(f1, 'has_truth') && f1.has_truth
    lines{end+1} = '## 解读';
    lines{end+1} = '';
    err_x = get_or_nan(f1, 'err_theta_x_mrad');
    err_y = get_or_nan(f1, 'err_theta_y_mrad');
    U_x   = get_or_nan(f1, 'U_theta_x_centroid_mrad');
    U_y   = get_or_nan(f1, 'U_theta_y_centroid_mrad');
    lines{end+1} = sprintf('- |Δθ_x| = %s vs U_x_centroid = %s → %s', ...
        fmt_num(abs(err_x)), fmt_num(U_x), ...
        coverage_label(abs(err_x), U_x));
    lines{end+1} = sprintf('- |Δθ_y| = %s vs U_y_centroid = %s → %s', ...
        fmt_num(abs(err_y)), fmt_num(U_y), ...
        coverage_label(abs(err_y), U_y));
    lines{end+1} = '';
    lines{end+1} = '注: Task 1 阶段 U_model / U_total_k2 尚未估计, 当前 U_centroid 可能';
    lines{end+1} = '低估了模型失配风险. Task 5/6 引入 stress simulation 与 kappa inflation 后,';
    lines{end+1} = 'U_used 会更保守.';
    lines{end+1} = '';
end

% --- 新增章节: 每 z 点质心拟合详情 ---
lines = append_per_z_table(lines, res, cfg);

% --- 新增章节: 图表说明 (per-pattern) ---
lines = append_per_pattern_figure_guide(lines);

lines{end+1} = '## 算法 QC 结论';
lines{end+1} = '';
lines{end+1} = sprintf('algorithm_qc_pass = **%s**', ternary_ch(algo_pass, 'true', 'false'));
qc_reason = safe_get_str(f1, 'algorithm_qc_reason', '');
if ~isempty(qc_reason)
    lines{end+1} = sprintf('原因: `%s`', qc_reason);
end
lines{end+1} = '';

% --- 新增章节: 未实现字段清单 (告诉读者哪些功能在后续 Task 添加) ---
lines = append_pending_tasks(lines);

verdict_str = safe_get_str(res, 'verdict_str', '');
if ~isempty(verdict_str)
    lines{end+1} = '## Legacy verdict (兼容字段)';
    lines{end+1} = '';
    lines{end+1} = sprintf('verdict_str = `%s`', verdict_str);
    if strcmp(cfg.report_mode, 'simulation')
        lines{end+1} = '';
        lines{end+1} = '**注意**: 此字段在仿真模式下仅为向后兼容. 真正的算法层判定应看 algorithm_qc.';
    end
end
lines{end+1} = '';

md = strjoin(lines, sprintf('\n'));
end


% ==========================================================
function md = build_run_root_md(results, cfg)
% run-root 多 pattern 中文报告
lines = {};
lines{end+1} = '# 远心度仿真算法汇总报告 (多 Pattern)';
lines{end+1} = '';
lines{end+1} = sprintf('生成时间: %s', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
lines{end+1} = sprintf('模式: %s', cfg.report_mode);
lines{end+1} = sprintf('Pattern 数量: %d', numel(results));
lines{end+1} = '';

% 顶层注入真值
if ~isempty(results) && isfield(results{1}, 'truth')
    t = results{1}.truth;
    lines{end+1} = '## 共享注入真值';
    lines{end+1} = '';
    lines{end+1} = sprintf('- θ_x_obj_truth      = %s mrad', ...
        fmt_num(safe_get_num(t, 'theta_x_obj_truth_mrad')));
    lines{end+1} = sprintf('- θ_y_obj_truth      = %s mrad', ...
        fmt_num(safe_get_num(t, 'theta_y_obj_truth_mrad')));
    lines{end+1} = sprintf('- stage_apparent_x   = %s mrad', ...
        fmt_num(safe_get_num(t, 'stage_apparent_x_mrad')));
    lines{end+1} = sprintf('- stage_apparent_y   = %s mrad', ...
        fmt_num(safe_get_num(t, 'stage_apparent_y_mrad')));
    lines{end+1} = '';
end

% 每 pattern 摘要
lines{end+1} = '## 各 Pattern 反算汇总';
lines{end+1} = '';
lines{end+1} = '| Pattern | algorithm_qc | θ_x_fit (mrad) | Δθ_x (mrad) | U_x_centroid | θ_y_fit | Δθ_y | U_y_centroid |';
lines{end+1} = '|---|---|---|---|---|---|---|---|';
for k = 1:numel(results)
    res = results{k};
    pname = safe_get_str(res, 'pattern_name', '?');
    has_fres = isfield(res, 'all_fres') && ~isempty(res.all_fres);
    if has_fres
        f1 = res.all_fres(1);
        algo_pass = isfield(f1, 'algorithm_qc_pass') && logical(f1.algorithm_qc_pass);
        qc_str    = ternary_ch(algo_pass, 'PASS', 'FAIL');
        fit_x     = fmt_num(get_or_nan(f1, 'theta_x_fit_mrad', 'theta_x_raw_mrad'));
        err_x     = fmt_num(get_or_nan(f1, 'err_theta_x_mrad'));
        U_x       = fmt_num(get_or_nan(f1, 'U_theta_x_centroid_mrad'));
        fit_y     = fmt_num(get_or_nan(f1, 'theta_y_fit_mrad', 'theta_y_raw_mrad'));
        err_y     = fmt_num(get_or_nan(f1, 'err_theta_y_mrad'));
        U_y       = fmt_num(get_or_nan(f1, 'U_theta_y_centroid_mrad'));
        lines{end+1} = sprintf('| %s | %s | %s | %s | %s | %s | %s | %s |', ...
            pname, qc_str, fit_x, err_x, U_x, fit_y, err_y, U_y);
    else
        lines{end+1} = sprintf('| %s | FAIL | - | - | - | - | - | - |', pname);
    end
end
lines{end+1} = '';

% 图表说明 (run-root)
lines = append_run_root_figure_guide(lines);

lines{end+1} = '## 说明';
lines{end+1} = '';
lines{end+1} = '- 本报告各 pattern 反算独立进行, 不合成';
lines{end+1} = '- algorithm_qc 为算法层 QC, Task 1 阶段为 legacy 别名 (= 旧 qc_pass)';
lines{end+1} = '- U_*_centroid 是由 WLS 斜率不确定度派生的 1-sigma; Task 6/7 后会有 U_model / U_total_k2';
lines{end+1} = '- 详细数据见同目录 `summary.json` / `summary_ch.json` 以及 `per_pattern_<name>/` 子目录';
lines{end+1} = '';

md = strjoin(lines, sprintf('\n'));
end


% ==========================================================
function lines = append_per_z_table(lines, res, cfg)
% 追加 "每 z 点质心拟合详情" 章节: 列出每个 z 用了多少帧, 拟合中心, σ, 误差
%
% 数据来源: res.all_zres_last_round (最后一轮的 per_zpoint 结果)
% 字段: z_actual_mm, N_kept, u_mean_pix, v_mean_pix, u_true_pix, v_true_pix,
%       err_u_mean_pix, err_v_mean_pix, sigma_u_mean_wls_pix (主 WLS 用的 σ),
%       sigma_u_mean_repeat/fit_pix (分量), algorithm_qc_pass

if ~isfield(res, 'all_zres_last_round') || isempty(res.all_zres_last_round)
    return;
end
zres_arr = res.all_zres_last_round;
n_z = numel(zres_arr);

lines{end+1} = '## 每 z 点质心拟合详情';
lines{end+1} = '';
lines{end+1} = sprintf('本次反算共扫描 **%d 个 z 位置**. 下表展示每个 z 用了多少帧通过 QC,', n_z);
lines{end+1} = '拟合得到的中心位置, 像素级不确定度 (σ_wls 进入远心度 WLS), 以及与真值的误差.';
lines{end+1} = '';

has_truth_any = false;
for i = 1:n_z
    if isfield(zres_arr(i), 'has_truth') && zres_arr(i).has_truth
        has_truth_any = true; break;
    end
end

if has_truth_any && strcmp(cfg.report_mode, 'simulation')
    % 仿真模式 + 含真值: 完整表
    lines{end+1} = '| z (mm) | N_kept | u_mean (pix) | u_true (pix) | Δu (pix) | σ_u_wls (pix) | v_mean (pix) | v_true (pix) | Δv (pix) | σ_v_wls (pix) | zres QC |';
    lines{end+1} = '|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|:---:|';
    for i = 1:n_z
        zr = zres_arr(i);
        z_mm    = safe_get_num(zr, 'z_actual_mm');
        N_kept  = get_or_int(zr, 'N_kept', 0);
        u_mean  = safe_get_num(zr, 'u_mean_pix');
        v_mean  = safe_get_num(zr, 'v_mean_pix');
        u_true  = safe_get_num(zr, 'u_true_pix');
        v_true  = safe_get_num(zr, 'v_true_pix');
        err_u   = safe_get_num(zr, 'err_u_mean_pix');
        err_v   = safe_get_num(zr, 'err_v_mean_pix');
        sig_u   = safe_get_num(zr, 'sigma_u_mean_wls_pix');
        sig_v   = safe_get_num(zr, 'sigma_v_mean_wls_pix');
        qc_pass = isfield(zr, 'qc_pass') && logical(zr.qc_pass);
        qc_str  = ternary_ch(qc_pass, 'PASS', 'FAIL');
        lines{end+1} = sprintf('| %s | %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |', ...
            fmt_num(z_mm), N_kept, ...
            fmt_pix(u_mean), fmt_pix(u_true), fmt_pix(err_u), fmt_pix(sig_u), ...
            fmt_pix(v_mean), fmt_pix(v_true), fmt_pix(err_v), fmt_pix(sig_v), ...
            qc_str);
    end
else
    % 实测模式或无真值: 精简表
    lines{end+1} = '| z (mm) | N_kept | u_mean (pix) | σ_u_wls (pix) | v_mean (pix) | σ_v_wls (pix) | zres QC |';
    lines{end+1} = '|---:|---:|---:|---:|---:|---:|:---:|';
    for i = 1:n_z
        zr = zres_arr(i);
        z_mm    = safe_get_num(zr, 'z_actual_mm');
        N_kept  = get_or_int(zr, 'N_kept', 0);
        u_mean  = safe_get_num(zr, 'u_mean_pix');
        v_mean  = safe_get_num(zr, 'v_mean_pix');
        sig_u   = safe_get_num(zr, 'sigma_u_mean_wls_pix');
        sig_v   = safe_get_num(zr, 'sigma_v_mean_wls_pix');
        qc_pass = isfield(zr, 'qc_pass') && logical(zr.qc_pass);
        qc_str  = ternary_ch(qc_pass, 'PASS', 'FAIL');
        lines{end+1} = sprintf('| %s | %d | %s | %s | %s | %s | %s |', ...
            fmt_num(z_mm), N_kept, ...
            fmt_pix(u_mean), fmt_pix(sig_u), ...
            fmt_pix(v_mean), fmt_pix(sig_v), qc_str);
    end
end
lines{end+1} = '';
lines{end+1} = '**字段说明**:';
lines{end+1} = '- `N_kept`: 该 z 通过单帧 QC + 3σ trim 后保留的帧数 (来自 per_zpoint)';
lines{end+1} = '- `u_mean / v_mean`: 保留帧的拟合中心均值 (pixel, 子像素)';
lines{end+1} = '- `u_true / v_true`: 仿真注入的真中心 (含远心度 θ × z 引起的横向漂移)';
lines{end+1} = '- `Δu / Δv = mean - true`: 该 z 点的反算偏差 (pixel)';
lines{end+1} = '- `σ_u_wls / σ_v_wls`: 该 z 点进入远心度 WLS 的中心不确定度. Task 1 阶段 = max(σ_repeat, σ_fit)';
lines{end+1} = '  详细分量 (σ_repeat / σ_fit / σ_model 待 Task 6) 见 `summary.json`';
lines{end+1} = '- `zres QC`: per_zpoint 聚合后的整体 QC (PASS 才进入远心度 WLS)';
lines{end+1} = '';
end


% ==========================================================
function lines = append_per_pattern_figure_guide(lines)
% 追加 "图表说明" 章节: 解释同目录 4 个 PNG 怎么看
lines{end+1} = '## 图表说明';
lines{end+1} = '';
lines{end+1} = '本目录下含 4 张关键图 (PNG, 与本报告同级目录):';
lines{end+1} = '';

lines{end+1} = '### `uz_vz.png` — u(z) / v(z) 拟合直线';
lines{end+1} = '';
lines{end+1} = '- **横轴**: z (mm), 离焦位置';
lines{end+1} = '- **纵轴**: 拟合中心 u_c 或 v_c (pixel)';
lines{end+1} = '- **蓝点**: 每个 z 点跨帧均值 (mean of u_c over N_kept 帧)';
lines{end+1} = '- **蓝实线**: 加权最小二乘 (WLS) 拟合直线';
lines{end+1} = '- **怎么看**:';
lines{end+1} = '  - 点紧贴直线 → 反算可靠';
lines{end+1} = '  - 点散开或弯曲 → 噪声大或 PSF 非线性, 远心度估计不准';
lines{end+1} = '  - 斜率 k_x_pix_per_mm × (p_um_per_pix / M) = θ_x_mrad';
lines{end+1} = '';

lines{end+1} = '### `residuals.png` — WLS 残差 vs z';
lines{end+1} = '';
lines{end+1} = '- **横轴**: z (mm)';
lines{end+1} = '- **纵轴**: 残差 (mean - WLS 拟合值, pixel)';
lines{end+1} = '- **怎么看**:';
lines{end+1} = '  - 残差散落在 0 附近, 在 ±σ 误差棒内 → 线性模型合理';
lines{end+1} = '  - 残差呈 U 形 / S 形系统性弯曲 → 有未建模非线性 (例如球差)';
lines{end+1} = '  - 某 z 残差异常大 → 该 z 单帧 fit 不稳, 应查 overlay 图';
lines{end+1} = '';

lines{end+1} = '### `budget.png` — 不确定度预算分解 (条形图)';
lines{end+1} = '';
lines{end+1} = '- **横轴**: 不确定度源 (fit / repeat / runout / dataset)';
lines{end+1} = '- **纵轴**: 方差贡献 (mrad²)';
lines{end+1} = '- **怎么看**: 哪一项最高即主因';
lines{end+1} = '  - `fit` 主导: 算法精度限制 → 增帧数 / 改 SNR / Task 4+ 模板算法';
lines{end+1} = '  - `repeat` 主导: 跨帧系统漂移 → 查 stage 稳定性';
lines{end+1} = '  - `runout` 主导: stage 跟焦有横移 → 重新标定 stage';
lines{end+1} = '  - `dataset` 主导: z 范围太窄 → 加 z 点';
lines{end+1} = '';

lines{end+1} = '### `sigma_centroid_vs_z.png` — 质心精度 vs z (log 纵轴)';
lines{end+1} = '';
lines{end+1} = '- **横轴**: z (mm)';
lines{end+1} = '- **纵轴**: σ (pix, log 标度)';
lines{end+1} = '- **三条线**:';
lines{end+1} = '  - `σ_repeat`: 跨帧实测散布 (std / √N_eff)';
lines{end+1} = '  - `σ_fit`: 算法自报 σ 的 RMS';
lines{end+1} = '  - `σ_gate`: max(repeat, fit), 进 WLS 用';
lines{end+1} = '- **怎么看**:';
lines{end+1} = '  - σ_repeat ≈ σ_fit → 算法 σ 估计合理 (Task 5 coverage calibration 会量化)';
lines{end+1} = '  - σ_repeat ≫ σ_fit → 算法**过度自信**, 低估了真实不确定度';
lines{end+1} = '  - σ_repeat ≪ σ_fit → 算法保守 (无害)';
lines{end+1} = '  - 大 |z| 处 σ 上翘 → PSF 模糊, 边缘检测不稳, 该 z 应低权或剔除';
lines{end+1} = '';
end


% ==========================================================
function lines = append_run_root_figure_guide(lines)
% run-root 顶层图表说明
lines{end+1} = '## 图表说明';
lines{end+1} = '';
lines{end+1} = '本目录下含 2 张汇总图:';
lines{end+1} = '';
lines{end+1} = '### `summary_theta_xy.png` — 各 pattern 反算 vs 真值';
lines{end+1} = '';
lines{end+1} = '- **横轴**: 9 个 pattern (A1-A4 / B1-B5)';
lines{end+1} = '- **纵轴**: θ_x / θ_y (mrad)';
lines{end+1} = '- **红虚线**: 注入真值';
lines{end+1} = '- **柱顶**: 各 pattern 反算值';
lines{end+1} = '- **怎么看**: 柱顶贴近红线 = 反算准确; 偏离 = 该 pattern bias';
lines{end+1} = '';
lines{end+1} = '### `summary_theta_err.png` — 反算误差柱状图';
lines{end+1} = '';
lines{end+1} = '- **纵轴**: |Δθ| (mrad)';
lines{end+1} = '- **怎么看**: 柱越短越好; 过高的 pattern 表明该 ROI / 算法在此 pattern 上不适用';
lines{end+1} = '  (Task 6 的 pattern × z acceptance table 会量化哪些 pattern 应 Reject / LowWeight)';
lines{end+1} = '';
end


% ==========================================================
function lines = append_pending_tasks(lines)
% 追加 "未实现字段清单" 章节, 告诉读者哪些数据要等后续 Task
lines{end+1} = '## 未实现字段清单 (待补充功能)';
lines{end+1} = '';
lines{end+1} = '当前报告中标记 ⏳ 的字段尚未在 Task 1 阶段实现. 完整功能路线图:';
lines{end+1} = '';
lines{end+1} = '| 字段 / 功能 | 待补 Task | 说明 |';
lines{end+1} = '|---|---|---|';
lines{end+1} = '| `sigma_model_*_pix` (单帧 / z 点) | **Task 6** | 模型失配不确定度 (stress simulation + LUT) |';
lines{end+1} = '| `sigma_mc_floor_*_pix` | **Task 5** | Monte Carlo random floor |';
lines{end+1} = '| `kappa_u / kappa_v` | **Task 5** | coverage calibration inflation factor |';
lines{end+1} = '| `U_theta_*_model_mrad` | **Task 6** | model-mismatch 在 θ 上的贡献 |';
lines{end+1} = '| `U_theta_*_total_k2_mrad` | **Task 7** | 合成 k=2 总不确定度 |';
lines{end+1} = '| `centroid_uncertainty_qc_pass` | **Task 5** | 单帧不确定度 QC (coverage 判据) |';
lines{end+1} = '| `coverage_qc_pass` | **Task 5** | Monte Carlo coverage 判据 (1σ ~ 68%, 2σ ~ 95%) |';
lines{end+1} = '| `bias_qc_pass` | **Task 5** | bias < 0.25 σ_used 判据 |';
lines{end+1} = '| `zero_slope_qc_pass` | **Task 7** | 零远心度仿真伪斜率判据 |';
lines{end+1} = '| `telecentricity_recovery_qc_pass` | **Task 7** | 算法整体远心度恢复能力 QC |';
lines{end+1} = '| pattern × z acceptance class (Pass/LowWeight/Reject) | **Task 6** | 哪些 pattern/z 进入主 WLS |';
lines{end+1} = '| template estimator (A3/A4/B 类大离焦救援) | **Task 2-4** | PSF-aware template forward model |';
lines{end+1} = '';
end


% ==========================================================
function s = fmt_num_pending(v)
% 待 Task 实现的字段格式化: NaN → "⏳ N/A", 数值正常显示
if ~isnumeric(v) || ~isscalar(v) || isnan(v)
    s = '⏳ N/A';
else
    s = fmt_num(v);
end
end


function s = fmt_pix(v)
% pixel 数值格式: 保留 4 位小数, NaN → 'N/A'
if ~isnumeric(v) || ~isscalar(v) || isnan(v)
    s = 'N/A';
else
    s = sprintf('%.4f', v);
end
end


function n = get_or_int(s, name, default)
if isfield(s, name) && isnumeric(s.(name)) && isscalar(s.(name))
    n = double(s.(name));
else
    n = default;
end
end


% ==========================================================
function s = fmt_num(v)
% 数值格式化: NaN 显示 'N/A', 否则保留 4-6 位有效数
if ~isnumeric(v) || ~isscalar(v) || isnan(v)
    s = 'N/A';
elseif abs(v) < 1e-12
    s = '0';
elseif abs(v) >= 0.01 && abs(v) < 1000
    s = sprintf('%.6f', v);
    % 去除尾部 0 让数字更清爽 (保留至少 4 位小数)
    s = regexprep(s, '(\.\d{4}\d*?)0+$', '$1');
else
    s = sprintf('%.3e', v);
end
end


function label = coverage_label(err_abs, U)
% 误差是否落在 U 内的中文标签
if isnan(err_abs) || isnan(U) || U <= 0
    label = '无法判定 (U 不可用)';
elseif err_abs <= U
    label = sprintf('✓ 落在 1σ 内 (err/U = %.2f)', err_abs / U);
elseif err_abs <= 2 * U
    label = sprintf('△ 落在 2σ 内 (err/U = %.2f)', err_abs / U);
else
    label = sprintf('✗ 超出 2σ (err/U = %.2f), 可能 U 低估', err_abs / U);
end
end


function s = ternary_ch(cond, a, b)
if cond, s = a; else, s = b; end
end


function v = get_or_nan(s, name, fallback)
if isfield(s, name) && isnumeric(s.(name)) && isscalar(s.(name))
    v = double(s.(name));
elseif nargin >= 3 && isfield(s, fallback) ...
        && isnumeric(s.(fallback)) && isscalar(s.(fallback))
    v = double(s.(fallback));
else
    v = NaN;
end
end


function v = safe_get_num(s, name)
if isstruct(s) && isfield(s, name) && isnumeric(s.(name)) && isscalar(s.(name))
    v = double(s.(name));
else
    v = NaN;
end
end


function v = safe_get_str(s, name, default)
if isstruct(s) && isfield(s, name) && (ischar(s.(name)) || isstring(s.(name)))
    v = char(s.(name));
else
    v = default;
end
end
