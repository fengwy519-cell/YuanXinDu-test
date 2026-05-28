function lut_struct = write_template_uncertainty_lut(coverage_table, out_path, mc_summary)
% write_template_uncertainty_lut  (Task 5C) coverage_table → template_uncertainty_lut.mat
%
% 用法:
%   lut = write_template_uncertainty_lut(coverage_table, 'cfg/template_uncertainty_lut.mat');
%   lut = write_template_uncertainty_lut(coverage_table, out_path, mc_summary);
%
% 输入:
%   coverage_table  compute_mc_coverage 输出 (struct array, 25 字段)
%   out_path        char/string, .mat 输出路径 (相对或绝对); 父目录不存在自动创建
%   mc_summary      (可选) run_nominal_mc_matrix 第二输出, 用于 meta 透传
%                   (preset_name / cfg_snapshot / mc_cfg_snapshot)
%
% 输出 lut_struct  struct:
%   .entries  [N × 1] struct array, 每元素:
%     .pattern                       char
%     .z_mm                          double
%     .kappa_u, .kappa_v             coverage_table.kappa_u/v (max(1, sqrt(E[r²])))
%     .sigma_mc_floor_u_pix          coverage_table.std_u_pix (sample std, 保守底)
%     .sigma_mc_floor_v_pix
%     .sigma_model_u_pix             cfg.template_default_sigma_model_pix (Task 6 stress 才填)
%     .sigma_model_v_pix             同
%     .nominal_acceptance_class      'Pass' | 'LowWeight' | 'Reject' | 'unknown'
%                                    (基于 5B coverage, 不是 Task 6 acceptance 表;
%                                    用前缀 'nominal_' 区分)
%     .acceptance_reason             char, 解释 LowWeight/Reject 原因
%     .n_seeds_used                  uint32, 当前 cell 实际样本数 (provenance)
%     .coverage_1sigma_u, .._v       float, 透传 (审计用)
%     .coverage_2sigma_u, .._v       float
%     .coverage_95_ellipse           float
%     .bias_u_pix, .bias_v_pix       float
%     .rmse_u_pix, .rmse_v_pix       float
%     .source                        'lut_file' (透传给 lookup 用)
%   .meta  struct:
%     .schema_version                '5C-v1'
%     .build_timestamp_iso           ISO 时间戳
%     .preset_name                   char (来自 mc_summary, 缺省 'unknown')
%     .n_entries                     uint32
%     .min_n_seeds_used              uint32, 所有 cell 的最小 n_used (sanity)
%     .n_pass / n_lowweight / n_reject / n_unknown  uint32, acceptance 分布
%     .cfg_snapshot                  来自 mc_summary (若有)
%     .mc_cfg_snapshot               来自 mc_summary (若有)
%
% 写出: save(out_path, 'lut_struct', '-v7')   (v7: MATLAB R2006a+ / Octave 全支持)
%
% Nominal acceptance 分类规则 (preliminary, Task 6 stress 后会重写):
%   Pass       : 两轴 coverage_1σ ∈ [0.63, 0.75], n_used >= 30, error_rate < 0.05
%   LowWeight  : 两轴 coverage_1σ ∈ [0.50, 0.85] (含 Pass 区), 但有任一不在 Pass
%   Reject     : insufficient_samples=true / error_rate > 0.20 / coverage_1σ 出 [0.50, 0.85]
%   unknown    : 其他兜底

if nargin < 3, mc_summary = struct(); end
assert(isstruct(coverage_table) && ~isempty(coverage_table), ...
    'write_template_uncertainty_lut:bad_cov', 'coverage_table 必须非空 struct array');
assert(ischar(out_path) || (isstring(out_path) && isscalar(out_path)), ...
    'write_template_uncertainty_lut:bad_path', 'out_path must be char/string scalar');
out_path = char(out_path);

% --- 父目录确保存在 ---
[parent_dir, ~, ~] = fileparts(out_path);
if ~isempty(parent_dir) && ~exist(parent_dir, 'dir')
    [ok, msg] = mkdir(parent_dir);
    if ~ok
        error('write_template_uncertainty_lut:mkdir_fail', ...
            '无法创建目录 %s: %s', parent_dir, msg);
    end
end

% --- 构 entries ---
N = numel(coverage_table);
entries = repmat(make_empty_lut_entry(), N, 1);

% sigma_model 默认 (Task 6 stress 才填真值)
if isstruct(mc_summary) && isfield(mc_summary, 'cfg_snapshot') ...
        && isfield(mc_summary.cfg_snapshot, 'template_default_sigma_model_pix')
    sigma_model_default = mc_summary.cfg_snapshot.template_default_sigma_model_pix;
else
    sigma_model_default = 0.05;
end

n_pass = 0; n_lw = 0; n_rej = 0; n_unk = 0;
min_n_used = uint32(intmax('uint32'));

for k = 1:N
    c = coverage_table(k);
    e = make_empty_lut_entry();

    e.pattern               = c.pattern;
    e.z_mm                  = c.z_mm;
    e.kappa_u               = guard_pos(c.kappa_u, 1);
    e.kappa_v               = guard_pos(c.kappa_v, 1);
    e.sigma_mc_floor_u_pix  = guard_nonneg(c.std_u_pix, 0);
    e.sigma_mc_floor_v_pix  = guard_nonneg(c.std_v_pix, 0);
    e.sigma_model_u_pix     = sigma_model_default;
    e.sigma_model_v_pix     = sigma_model_default;

    [e.nominal_acceptance_class, e.acceptance_reason] = classify_acceptance(c);

    e.n_seeds_used          = c.n_seeds_used;
    e.coverage_1sigma_u     = c.coverage_1sigma_u;
    e.coverage_1sigma_v     = c.coverage_1sigma_v;
    e.coverage_2sigma_u     = c.coverage_2sigma_u;
    e.coverage_2sigma_v     = c.coverage_2sigma_v;
    e.coverage_95_ellipse   = c.coverage_95_ellipse;
    e.bias_u_pix            = c.bias_u_pix;
    e.bias_v_pix            = c.bias_v_pix;
    e.rmse_u_pix            = c.rmse_u_pix;
    e.rmse_v_pix            = c.rmse_v_pix;
    e.source                = 'lut_file';

    entries(k) = e;

    switch e.nominal_acceptance_class
        case 'Pass',      n_pass = n_pass + 1;
        case 'LowWeight', n_lw   = n_lw   + 1;
        case 'Reject',    n_rej  = n_rej  + 1;
        otherwise,        n_unk  = n_unk  + 1;
    end
    if c.n_seeds_used > 0 && c.n_seeds_used < min_n_used
        min_n_used = c.n_seeds_used;
    end
end

% --- meta ---
meta = struct( ...
    'schema_version',    '5C-v1', ...
    'build_timestamp_iso', local_iso_now(), ...
    'preset_name',       get_or(mc_summary, 'preset_name', 'unknown'), ...
    'n_entries',         uint32(N), ...
    'min_n_seeds_used',  min_n_used, ...
    'n_pass',            uint32(n_pass), ...
    'n_lowweight',       uint32(n_lw), ...
    'n_reject',          uint32(n_rej), ...
    'n_unknown',         uint32(n_unk), ...
    'cfg_snapshot',      get_or(mc_summary, 'cfg_snapshot',    struct()), ...
    'mc_cfg_snapshot',   get_or(mc_summary, 'mc_cfg_snapshot', struct()));

lut_struct = struct('entries', entries, 'meta', meta);

% --- save .mat ---
% -v7: 既 MATLAB 兼容也 Octave 兼容. -v7.3 是 HDF5, Octave 支持要 hdf5 包.
save(out_path, 'lut_struct', '-v7');

end


% =========================================================================
function e = make_empty_lut_entry()
e = struct( ...
    'pattern',                   '', ...
    'z_mm',                      0, ...
    'kappa_u',                   1, ...
    'kappa_v',                   1, ...
    'sigma_mc_floor_u_pix',      0, ...
    'sigma_mc_floor_v_pix',      0, ...
    'sigma_model_u_pix',         0, ...
    'sigma_model_v_pix',         0, ...
    'nominal_acceptance_class',  'unknown', ...
    'acceptance_reason',         '', ...
    'n_seeds_used',              uint32(0), ...
    'coverage_1sigma_u',         NaN, ...
    'coverage_1sigma_v',         NaN, ...
    'coverage_2sigma_u',         NaN, ...
    'coverage_2sigma_v',         NaN, ...
    'coverage_95_ellipse',       NaN, ...
    'bias_u_pix',                NaN, ...
    'bias_v_pix',                NaN, ...
    'rmse_u_pix',                NaN, ...
    'rmse_v_pix',                NaN, ...
    'source',                    'lut_file');
end


function [cls, reason] = classify_acceptance(c)
% Preliminary nominal acceptance (Task 6 stress 后会精化).
if c.insufficient_samples
    cls = 'Reject';
    reason = sprintf('insufficient_samples (n_used=%u)', c.n_seeds_used);
    return;
end
if c.error_rate > 0.20
    cls = 'Reject';
    reason = sprintf('error_rate=%.2f > 0.20', c.error_rate);
    return;
end
c1u = c.coverage_1sigma_u;
c1v = c.coverage_1sigma_v;
if ~isfinite(c1u) || ~isfinite(c1v)
    cls = 'unknown';
    reason = 'coverage_1σ non-finite';
    return;
end
in_pass = @(x) (x >= 0.63 && x <= 0.75);
in_lw   = @(x) (x >= 0.50 && x <= 0.85);
if in_pass(c1u) && in_pass(c1v)
    cls = 'Pass';
    reason = '';
elseif in_lw(c1u) && in_lw(c1v)
    cls = 'LowWeight';
    reason = sprintf('cov1σ=(%.2f,%.2f) outside Pass [0.63,0.75]', c1u, c1v);
else
    cls = 'Reject';
    reason = sprintf('cov1σ=(%.2f,%.2f) outside LowWeight [0.50,0.85]', c1u, c1v);
end
end


function v = guard_pos(x, default_v)
if isfinite(x) && x > 0, v = x; else, v = default_v; end
end


function v = guard_nonneg(x, default_v)
if isfinite(x) && x >= 0, v = x; else, v = default_v; end
end


function v = get_or(s, fname, default_v)
if isstruct(s) && isfield(s, fname), v = s.(fname); else, v = default_v; end
end


function ts = local_iso_now()
c = clock;
ts = sprintf('%04d-%02d-%02dT%02d:%02d:%02d', ...
    c(1), c(2), c(3), c(4), c(5), floor(c(6)));
end
