function lut = lookup_template_uncertainty_lut(pattern_name, z_mm, cfg)
% lookup_template_uncertainty_lut  (Task 4B / 5C) 查 template 不确定度 LUT
%
% 用法:
%   lut = lookup_template_uncertainty_lut('A2', 0.5, cfg);
%
% 输入:
%   pattern_name   char, 'A1'..'A4' | 'B1'..'B5'
%   z_mm           标量, 当前 z (mm)
%   cfg            项目 cfg, 用字段:
%                    .template_uncertainty_mode             'stub' | 'lut'
%                    .template_uncertainty_lut_path         (lut 模式才用)
%                    .template_default_*                    (fallback / stub)
%
% 输出:
%   lut   struct:
%     .pattern                     pattern_name (透传)
%     .z_mm                        z_mm (透传); lut 模式下若 cache 命中, 是 LUT
%                                    中实际选中的 z (最近邻), 而不是输入 z_mm
%     .kappa_u, .kappa_v           inflation factor (默认 1.0)
%     .sigma_mc_floor_u_pix        Monte Carlo σ 下限 (pix)
%     .sigma_mc_floor_v_pix
%     .sigma_model_u_pix           模型失配 bias 上限 (pix)
%     .sigma_model_v_pix
%     .nominal_acceptance_class    'unknown' | 'Pass' | 'LowWeight' | 'Reject'
%                                   stub 阶段返回 'unknown', lut 命中后取 LUT 字段
%     .source                      'cfg_default' (stub) |
%                                  'cfg_default_fallback' (lut 但 LUT 文件不存在 /
%                                    pattern 不在 LUT) |
%                                  'lut_file' (lut 命中)
%
% 设计:
%   mode='stub' (Task 4B 默认): 直接返回 cfg 默认.
%   mode='lut' (Task 5C 后):
%     1. cfg.template_uncertainty_lut_path 指向 .mat 文件
%     2. 文件不存在 → warn 一次 + 退回 cfg 默认 (source='cfg_default_fallback')
%     3. 文件存在 → load (persistent cache, 防每帧 disk IO) →
%        按 (pattern, z) 查 entry:
%        - 同 pattern 中找最近 z (绝对差最小)
%        - pattern 不在 LUT → warn 一次 + 退回 cfg 默认
%     4. 命中 entry → 拷其字段到输出 struct
%
% 注意 LUT 文件路径变更后 cache 会 stale; cache key 含 abspath(lut_path) + mtime,
% 文件被更新 / 替换会自动 reload.

if nargin < 3 || isempty(cfg)
    error('lookup_template_uncertainty_lut:no_cfg', ...
        'cfg required for default values');
end

mode = 'stub';
if isfield(cfg, 'template_uncertainty_mode')
    mode = char(cfg.template_uncertainty_mode);
end

switch lower(mode)
    case 'stub'
        lut = build_default_lut(pattern_name, z_mm, cfg);

    case 'lut'
        lut = lookup_from_mat(pattern_name, z_mm, cfg);

    otherwise
        error('lookup_template_uncertainty_lut:bad_mode', ...
            'cfg.template_uncertainty_mode=%s not in {stub,lut}', mode);
end

end


% =========================================================================
function lut = lookup_from_mat(pattern_name, z_mm, cfg)
% Persistent cache + 文件不存在 fallback.
persistent cached_path cached_mtime cached_lut_struct warned_missing warned_patterns
if isempty(warned_missing),  warned_missing  = false; end
if isempty(warned_patterns), warned_patterns = {};    end

lut_path = '';
if isfield(cfg, 'template_uncertainty_lut_path')
    lut_path = char(cfg.template_uncertainty_lut_path);
end

if isempty(lut_path) || ~exist(lut_path, 'file')
    if ~warned_missing
        warning('lookup_template_uncertainty_lut:lut_file_missing', ...
            ['cfg.template_uncertainty_mode=lut but file not found: %s. ', ...
             'Falling back to cfg defaults (per-pattern warn once).'], lut_path);
        warned_missing = true;
    end
    lut = build_default_lut(pattern_name, z_mm, cfg);
    lut.source = 'cfg_default_fallback';
    return;
end

% --- 检查 cache 是否 stale (path 或 mtime 变了) ---
abs_path = lut_path;   % 不强行 abspath, 相对路径足够 (cfg 一致)
d = dir(lut_path);
cur_mtime = NaN;
if numel(d) == 1, cur_mtime = d.datenum; end

if ~strcmp(cached_path, abs_path) || isnan(cur_mtime) || ...
        isempty(cached_mtime) || cur_mtime ~= cached_mtime
    S = load(lut_path, 'lut_struct');
    if ~isfield(S, 'lut_struct') || ~isstruct(S.lut_struct) ...
            || ~isfield(S.lut_struct, 'entries')
        warning('lookup_template_uncertainty_lut:bad_lut_schema', ...
            'LUT file %s 缺 lut_struct.entries; fallback to cfg defaults', lut_path);
        lut = build_default_lut(pattern_name, z_mm, cfg);
        lut.source = 'cfg_default_fallback';
        return;
    end
    cached_path       = abs_path;
    cached_mtime      = cur_mtime;
    cached_lut_struct = S.lut_struct;
    % 文件变了, 重置 pattern-missing warning 集合
    warned_patterns = {};
end

entries = cached_lut_struct.entries;
mask = strcmp({entries.pattern}, char(pattern_name));
if ~any(mask)
    if ~any(strcmp(warned_patterns, char(pattern_name)))
        warning('lookup_template_uncertainty_lut:pattern_missing', ...
            ['pattern=%s 不在 LUT (%s); fallback to cfg defaults ', ...
             '(per-pattern warn once)'], char(pattern_name), lut_path);
        warned_patterns{end+1} = char(pattern_name); %#ok<AGROW>
    end
    lut = build_default_lut(pattern_name, z_mm, cfg);
    lut.source = 'cfg_default_fallback';
    return;
end

% pattern 命中, 同 pattern 中找最近 z
cand = entries(mask);
[~, k_min] = min(abs([cand.z_mm] - z_mm));
e = cand(k_min);

% 拼输出 struct (字段集合与 build_default_lut 严格一致)
lut = struct( ...
    'pattern',                  e.pattern, ...
    'z_mm',                     e.z_mm, ...
    'kappa_u',                  e.kappa_u, ...
    'kappa_v',                  e.kappa_v, ...
    'sigma_mc_floor_u_pix',     e.sigma_mc_floor_u_pix, ...
    'sigma_mc_floor_v_pix',     e.sigma_mc_floor_v_pix, ...
    'sigma_model_u_pix',        e.sigma_model_u_pix, ...
    'sigma_model_v_pix',        e.sigma_model_v_pix, ...
    'nominal_acceptance_class', char(e.nominal_acceptance_class), ...
    'source',                   'lut_file');

end


% =========================================================================
function lut = build_default_lut(pattern_name, z_mm, cfg)
% Read defaults from cfg with isfield 兜底 (老 cfg 不含 Task 4B 字段时给硬编码).
kappa = get_or(cfg, 'template_default_kappa', 1.0);
mc    = get_or(cfg, 'template_default_sigma_mc_floor_pix', 0.01);
model = get_or(cfg, 'template_default_sigma_model_pix', 0.05);

lut = struct( ...
    'pattern',                  char(pattern_name), ...
    'z_mm',                     z_mm, ...
    'kappa_u',                  kappa, ...
    'kappa_v',                  kappa, ...
    'sigma_mc_floor_u_pix',     mc, ...
    'sigma_mc_floor_v_pix',     mc, ...
    'sigma_model_u_pix',        model, ...
    'sigma_model_v_pix',        model, ...
    'nominal_acceptance_class', 'unknown', ...
    'source',                   'cfg_default');
end


function v = get_or(s, fname, default_val)
if isfield(s, fname)
    v = s.(fname);
else
    v = default_val;
end
end
