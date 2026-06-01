function summary_struct = write_summary_json(payload, output_path, cfg)
% write_summary_json  (Task 1) 把仿真/实测 summary 序列化为 JSON 文件
%
% 用法:
%   s = write_summary_json(res, output_path, cfg);            % per-pattern
%   s = write_summary_json(results_cell, output_path, cfg);   % run-root (多 pattern)
%
% 输入:
%   payload      struct      : run_pattern_telecentricity 的 res → per_pattern 模式
%                cell array  : {res1, res2, ...} → run_root 模式
%   output_path  char        : 完整路径 (如 'output/run_xxx/summary.json')
%   cfg          struct      : 用到 cfg.report_mode ('simulation' | 'measurement')
%                                       cfg.theta_spec_mrad (实测模式 verdict 用)
%
% 输出:
%   summary_struct  写入文件的同款 struct (供调用方/单元测试断言)
%
% JSON 结构 (per_pattern, simulation mode 示例):
%   {
%     "mode": "simulation",
%     "pattern_name": "A2",
%     "has_truth": true,
%     "algorithm_qc": {
%       "algorithm_qc_pass": true,
%       "algorithm_qc_stage": "legacy_alias",
%       "centroid_uncertainty_qc_pass": null,
%       "coverage_qc_pass": null,
%       "bias_qc_pass": null,
%       "zero_slope_qc_pass": null,
%       "telecentricity_recovery_qc_pass": null
%     },
%     "truth": {"theta_x_mrad": 0.1, "theta_y_mrad": 0.0, "theta_total_mrad": 0.1,
%               "source": "zpoint_truth_wls"},
%     "fit":   {"theta_x_mrad": 0.099, "theta_y_mrad": 0.001, "theta_total_mrad": 0.099},
%     "error": {"theta_x_mrad": -0.001, ...},
%     "uncertainty": {"U_theta_x_total_k2_mrad": null, ...,
%                     "stage": "legacy_alias"},
%     "legacy_or_measurement_verdict": {
%       "value": "PASS",
%       "note": "Simulation mode: this is algorithm-level QC, not final measurement verdict."
%     }
%   }
%
% Task 1 设计原则:
%   - 不伪造不存在的不确定度分量 (NaN → null)
%   - 仿真模式下 legacy_or_measurement_verdict 带 note 说明语义
%   - 实测模式下省略 truth/error 字段
%   - run_root JSON 含 per_pattern 子 dict + 顶层 truth/aggregate
%
% 实现说明:
%   - jsonencode + PrettyPrint=true (R2020a+); 老版本回退到无 PrettyPrint
%   - NaN 序列化策略: 转 [] 让 jsonencode 写成 "null" (跨版本一致)

if nargin < 3
    error('write_summary_json:invalid', 'cfg is required');
end
if ~ischar(output_path) || isempty(output_path)
    error('write_summary_json:invalid', 'output_path must be non-empty char');
end

% --- 构建 summary struct ---
if iscell(payload)
    summary_struct = build_run_root(payload, cfg);
elseif isstruct(payload)
    summary_struct = build_per_pattern(payload, cfg);
else
    error('write_summary_json:invalid', ...
        'payload must be a res struct or cell array of res structs');
end

% --- 序列化 + 写文件 ---
% MATLAB R2020a+ jsonencode 原生把 NaN/Inf 编码为 "null", 不需要预处理.
% (旧 MATLAB 会 error 或输出 "NaN", 此时升级 MATLAB 或加 nan_to_null 兜底.)
try
    json_str = jsonencode(summary_struct, 'PrettyPrint', true);
catch
    json_str = jsonencode(summary_struct);
end

[dir_path, ~, ~] = fileparts(output_path);
if ~isempty(dir_path) && ~exist(dir_path, 'dir')
    mkdir(dir_path);
end

fid = fopen(output_path, 'w');
if fid < 0
    error('write_summary_json:io', 'cannot open %s for write', output_path);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s', json_str);

end


% ==========================================================
function s = build_per_pattern(res, cfg)
% 构造 per-pattern summary struct
s = struct();
s.mode = cfg.report_mode;
s.pattern_name = '';
if isfield(res, 'pattern_name'), s.pattern_name = char(res.pattern_name); end

% 从 res.all_fres(1) 提取关键字段 (qc_pass 才有 truth/fit 数值)
has_fres = isfield(res, 'all_fres') && ~isempty(res.all_fres);
if has_fres
    f1 = res.all_fres(1);
else
    f1 = empty_fres();
end

s.has_truth = isfield(f1, 'has_truth') && f1.has_truth;

% --- algorithm_qc ---
s.algorithm_qc = struct();
if isfield(f1, 'algorithm_qc_pass')
    s.algorithm_qc.algorithm_qc_pass = logical(f1.algorithm_qc_pass);
else
    s.algorithm_qc.algorithm_qc_pass = false;
end
if isfield(f1, 'algorithm_qc_stage')
    s.algorithm_qc.algorithm_qc_stage = char(f1.algorithm_qc_stage);
else
    s.algorithm_qc.algorithm_qc_stage = 'legacy_alias';
end
% Task 5/6/7 升级后填; 现阶段统一 NaN (序列化为 null)
s.algorithm_qc.centroid_uncertainty_qc_pass    = NaN;
s.algorithm_qc.coverage_qc_pass                = NaN;
s.algorithm_qc.bias_qc_pass                    = NaN;
s.algorithm_qc.zero_slope_qc_pass              = NaN;
s.algorithm_qc.telecentricity_recovery_qc_pass = NaN;

% --- truth / fit / error: 仅 simulation 模式显示 truth 和 error ---
if strcmp(cfg.report_mode, 'simulation')
    s.truth = struct( ...
        'theta_x_mrad',     get_or_nan(f1, 'theta_x_truth_mrad'), ...
        'theta_y_mrad',     get_or_nan(f1, 'theta_y_truth_mrad'), ...
        'theta_total_mrad', get_or_nan(f1, 'theta_truth_mrad'), ...
        'source',           get_or_str(f1, 'theta_truth_source', 'none'));
    s.error = struct( ...
        'theta_x_mrad',     get_or_nan(f1, 'err_theta_x_mrad'), ...
        'theta_y_mrad',     get_or_nan(f1, 'err_theta_y_mrad'), ...
        'theta_total_mrad', get_or_nan(f1, 'err_theta_mrad'));
end

s.fit = struct( ...
    'theta_x_mrad',     get_or_nan(f1, 'theta_x_fit_mrad', 'theta_x_raw_mrad'), ...
    'theta_y_mrad',     get_or_nan(f1, 'theta_y_fit_mrad', 'theta_y_raw_mrad'), ...
    'theta_total_mrad', get_or_nan(f1, 'theta_fit_mrad',   'theta_raw_mrad'));

% --- uncertainty ---
s.uncertainty = struct( ...
    'U_theta_x_centroid_mrad', get_or_nan(f1, 'U_theta_x_centroid_mrad'), ...
    'U_theta_y_centroid_mrad', get_or_nan(f1, 'U_theta_y_centroid_mrad'), ...
    'U_theta_x_model_mrad',    get_or_nan(f1, 'U_theta_x_model_mrad'), ...
    'U_theta_y_model_mrad',    get_or_nan(f1, 'U_theta_y_model_mrad'), ...
    'U_theta_x_wls_mrad',      get_or_nan(f1, 'U_theta_x_wls_mrad'), ...
    'U_theta_y_wls_mrad',      get_or_nan(f1, 'U_theta_y_wls_mrad'), ...
    'U_theta_x_total_k2_mrad', get_or_nan(f1, 'U_theta_x_total_k2_mrad'), ...
    'U_theta_y_total_k2_mrad', get_or_nan(f1, 'U_theta_y_total_k2_mrad'), ...
    'stage',                   'legacy_alias');

% --- legacy_or_measurement_verdict ---
verdict_value = '';
if isfield(res, 'verdict_str'), verdict_value = char(res.verdict_str); end
s.legacy_or_measurement_verdict = struct();
s.legacy_or_measurement_verdict.value = verdict_value;
if strcmp(cfg.report_mode, 'simulation')
    s.legacy_or_measurement_verdict.note = ...
        ['Simulation mode: this is algorithm-level QC, not a final ' ...
         'measurement verdict. The verdict_str value is preserved for ' ...
         'backward compatibility only.'];
else
    s.legacy_or_measurement_verdict.note = ...
        'Measurement mode: verdict reflects (theta + U_k2) vs theta_spec.';
end

end


% ==========================================================
function s = build_run_root(results, cfg)
% 构造 run-root summary struct (多 pattern)
s = struct();
s.mode = cfg.report_mode;

n = numel(results);
pattern_list = cell(1, n);
for k = 1:n
    if isstruct(results{k}) && isfield(results{k}, 'pattern_name')
        pattern_list{k} = char(results{k}.pattern_name);
    else
        pattern_list{k} = '';
    end
end
s.pattern_list = pattern_list;
s.n_patterns = n;

% 顶层 truth: 取首个 res 的 truth (run_end_to_end_demo 所有 pattern 共享 truth)
if n >= 1 && isstruct(results{1}) && isfield(results{1}, 'truth')
    t = results{1}.truth;
    s.truth = struct();
    if isfield(t, 'theta_x_obj_truth_mrad')
        s.truth.theta_x_obj_truth_mrad = t.theta_x_obj_truth_mrad;
    else
        s.truth.theta_x_obj_truth_mrad = NaN;
    end
    if isfield(t, 'theta_y_obj_truth_mrad')
        s.truth.theta_y_obj_truth_mrad = t.theta_y_obj_truth_mrad;
    else
        s.truth.theta_y_obj_truth_mrad = NaN;
    end
    if isfield(t, 'stage_apparent_x_mrad')
        s.truth.stage_apparent_x_mrad = t.stage_apparent_x_mrad;
    else
        s.truth.stage_apparent_x_mrad = NaN;
    end
    if isfield(t, 'stage_apparent_y_mrad')
        s.truth.stage_apparent_y_mrad = t.stage_apparent_y_mrad;
    else
        s.truth.stage_apparent_y_mrad = NaN;
    end
end

% per_pattern: 字段名安全化 (避免 'A1' 类合法但有歧义的字符)
s.per_pattern = struct();
for k = 1:n
    pname = pattern_list{k};
    if isempty(pname), continue; end
    s.per_pattern.(pname) = build_per_pattern(results{k}, cfg);
end

end


% ==========================================================
function f1 = empty_fres()
% 构造一个空的 fres 占位 (qc_fail 时所有字段 NaN)
f1 = struct();
f1.has_truth                = false;
f1.algorithm_qc_pass        = false;
f1.algorithm_qc_stage       = 'legacy_alias';
f1.theta_x_fit_mrad         = NaN;
f1.theta_y_fit_mrad         = NaN;
f1.theta_fit_mrad           = NaN;
f1.theta_x_truth_mrad       = NaN;
f1.theta_y_truth_mrad       = NaN;
f1.theta_truth_mrad         = NaN;
f1.theta_truth_source       = 'none';
f1.err_theta_x_mrad         = NaN;
f1.err_theta_y_mrad         = NaN;
f1.err_theta_mrad           = NaN;
f1.U_theta_x_centroid_mrad  = NaN;
f1.U_theta_y_centroid_mrad  = NaN;
f1.U_theta_x_model_mrad     = NaN;
f1.U_theta_y_model_mrad     = NaN;
f1.U_theta_x_wls_mrad       = NaN;
f1.U_theta_y_wls_mrad       = NaN;
f1.U_theta_x_total_k2_mrad  = NaN;
f1.U_theta_y_total_k2_mrad  = NaN;
end


function v = get_or_nan(s, name, fallback)
% 字段不存在时返回 NaN; 第三参数可选 fallback 字段
if isfield(s, name) && isnumeric(s.(name)) && isscalar(s.(name))
    v = double(s.(name));
elseif nargin >= 3 && isfield(s, fallback) ...
        && isnumeric(s.(fallback)) && isscalar(s.(fallback))
    v = double(s.(fallback));
else
    v = NaN;
end
end


function v = get_or_str(s, name, default)
if isfield(s, name) && (ischar(s.(name)) || isstring(s.(name)))
    v = char(s.(name));
else
    v = default;
end
end


% nan_to_null helper 移除: MATLAB R2020a+ jsonencode 原生处理 NaN → null.
% 如发现旧 MATLAB 输出 "NaN" 字面量, 重新引入并改 sentinel 即可.
