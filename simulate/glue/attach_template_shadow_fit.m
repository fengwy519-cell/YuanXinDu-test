function fr = attach_template_shadow_fit(fr, patch, feature_spec, cfg, ...
                                          z_mm, u_init_pix, v_init_pix)
% attach_template_shadow_fit  (Task 3 + 4C) 把 template centroid fit 挂到
%   fr.diagnostics.template; 在 cfg.estimator_mode='template_primary' + 白名单
%   pattern + template 成功的条件下, 进一步用 template 结果替代 legacy 主字段.
%
% 用法 (在 run_pattern_telecentricity 主循环, 三件套 alias 之后调用):
%   fr = attach_template_shadow_fit(fr, patch, feature_spec, cfg, z, u_init, v_init);
%
% 行为:
%   cfg.estimator_mode == 'legacy' (默认):
%       no-op, 直接返回 fr (零开销, legacy 路径完全 dormant).
%
%   cfg.estimator_mode == 'template_shadow':
%       1. 调 fit_template_center → 挂 fr.diagnostics.template (诊断);
%       2. **不替换** 任何 fr 顶层字段, legacy 主结果 bit-exact 不变;
%       3. try/catch 兜底.
%
%   cfg.estimator_mode == 'template_primary':
%       1. 调 fit_template_center → 挂 fr.diagnostics.template;
%       2. 当且仅当满足以下三个条件全部为真时, 把 fr.u_c_pix / v_c_pix /
%          sigma_center_*_pix 替换为 template fit 的 u_fit_pix / sigma_used_*:
%            (a) feature_spec.name ∈ cfg.template_primary_patterns 白名单
%            (b) template_result.success == true
%            (c) template_result.sigma_used_*_pix isfinite
%          替换后:
%            - fr.qc_pass = true, fr.qc_reason = 'template_primary_ok'
%            - 重跑 add_fit_alias_fields / add_algorithm_qc_alias_fields
%              让 err_* / u_fit_pix / sigma_used_* 等派生字段同步更新
%            - fr.diagnostics.template.primary_replaced = true
%            - fr.diagnostics.template.legacy_backup     = {legacy u/v/sigma/qc}
%       3. 不满足条件 (白名单外 / template fail / σ 非 finite): 行为同 shadow,
%          fr 顶层字段不变 (bit-exact with legacy).
%
% 输入:
%   fr             单帧拟合结果 (来自 fit_feature_center, 含 fr.diagnostics)
%   patch          simulate_feature_patch 输出 (用 patch.I_DN)
%   feature_spec   build_feature_spec 输出 (.type / .name)
%   cfg            项目 cfg
%   z_mm           当前 z (mm), 透传给 fit_template_center 内部 compute_psf_sigma
%   u_init_pix     模板拟合初值中心 u (建议与 legacy fit 同初值: patch 几何中心)
%   v_init_pix     同
%
% 输出:
%   fr             shadow 模式下顶层字段 bit-exact 不变, 仅嵌套 diagnostics 加 .template;
%                  primary 模式 + 白名单命中且 template 成功时, u_c_pix / v_c_pix /
%                  sigma_center_*_pix / qc_pass / qc_reason 被替换; err_* 自动重算;
%                  diagnostics.template.{primary_replaced, legacy_backup} 记录.
%
% 设计要点:
%   1. legacy 默认零侵入 (bit-exact 守护见 test_run_pattern_template_shadow);
%   2. 白名单替换只动 6 个 fr 字段 (u_c_pix / v_c_pix / sigma_center_u/v_pix /
%      qc_pass / qc_reason), 其他字段都靠 add_fit_alias_fields 重算同步;
%   3. struct array 字段一致性 (docs/archive/CONTEXT.md §8.4): 同一 pattern run 内, 所有
%      frame 要么全替换要么全不替换 (whitelist 是 pattern-level 决定), 顶层
%      fr 字段集不变 (sigma_center_*_pix 等本来就存在, 只是值改了);
%   4. try/catch 兜底确保 template 异常不崩 legacy.

if ~isfield(cfg, 'estimator_mode') || strcmp(cfg.estimator_mode, 'legacy')
    return;
end

% 防御: 确保 fr.diagnostics 存在 (legacy fit 的 fill_default_fields 已建)
if ~isfield(fr, 'diagnostics') || ~isstruct(fr.diagnostics)
    fr.diagnostics = struct();
end

% --- 抗 pixel-locking: coarse→fine 初值播种 (2026-06 诊断 H2 后接入) ---
% 默认把模板优化器的初值从 patch 中心(整数像素,易锁)换成 legacy 质心(亚像素,gain≈1),
% 并跳过 NCC(NCC 会把好的亚像素初值重定位回整数栅格)。legacy qc 失败 / 越界时回退旧行为。
u_init = u_init_pix;
v_init = v_init_pix;
t_opts = struct();
if isfield(cfg, 'template_solver') && ~isempty(cfg.template_solver)
    t_opts.solver = cfg.template_solver;
end
[Ni_v_loc, Ni_u_loc] = size(patch.I_DN);
seed_from_legacy = isfield(cfg, 'template_seed_from_legacy') && cfg.template_seed_from_legacy ...
    && isfield(fr, 'qc_pass') && fr.qc_pass ...
    && isfield(fr, 'u_c_pix') && isfinite(fr.u_c_pix) && fr.u_c_pix >= 1 && fr.u_c_pix <= Ni_u_loc ...
    && isfield(fr, 'v_c_pix') && isfinite(fr.v_c_pix) && fr.v_c_pix >= 1 && fr.v_c_pix <= Ni_v_loc;
if seed_from_legacy
    u_init = fr.u_c_pix;
    v_init = fr.v_c_pix;
    t_opts.use_ncc_init = false;   % 已有好的亚像素初值, 不让 NCC 重定位回整数栅格
end

try
    template_result = fit_template_center(patch.I_DN, feature_spec, ...
        u_init, v_init, z_mm, cfg, t_opts);
catch ME
    % 不能让 template 异常崩 legacy. 填 success=false stub, 保留 error_id
    % 供后续审计.
    template_result = struct( ...
        'success',           false, ...
        'u_fit_pix',         NaN, ...
        'v_fit_pix',         NaN, ...
        'sigma_used_u_pix',  NaN, ...
        'sigma_used_v_pix',  NaN, ...
        'sigma_psf_pix',     NaN, ...
        'z_mm',              z_mm, ...
        'error_id',          ME.identifier, ...
        'error_message',     ME.message);
end

fr.diagnostics.template = template_result;

% Task 4C: template_primary 主结果替换 (白名单 + template 成功才动)
if strcmp(cfg.estimator_mode, 'template_primary') ...
        && local_is_in_primary_whitelist(feature_spec, cfg) ...
        && local_template_replaceable(template_result)
    fr = local_apply_primary_replacement(fr, template_result);
end

end


% ============================================================
%  Local helpers
% ============================================================

function flag = local_is_in_primary_whitelist(feature_spec, cfg)
% 检查 feature_spec.name 是否在 cfg.template_primary_patterns 白名单内.
flag = false;
if ~isfield(cfg, 'template_primary_patterns'), return; end
if ~iscell(cfg.template_primary_patterns), return; end
if ~isfield(feature_spec, 'name'), return; end
if ~(ischar(feature_spec.name) || isstring(feature_spec.name)), return; end
nm = char(feature_spec.name);
flag = any(strcmp(nm, cfg.template_primary_patterns));
end


function flag = local_template_replaceable(template_result)
% 检查 template 结果是否值得替换 legacy (成功 + 输出有限数).
flag = false;
if ~isstruct(template_result), return; end
if ~isfield(template_result, 'success') || ~template_result.success, return; end
need = {'u_fit_pix', 'v_fit_pix', 'sigma_used_u_pix', 'sigma_used_v_pix'};
for k = 1:numel(need)
    if ~isfield(template_result, need{k}), return; end
    if ~isfinite(template_result.(need{k})), return; end
end
flag = true;
end


function fr = local_apply_primary_replacement(fr, template_result)
% 把 legacy 主字段 (中心/sigma/qc) 替换为 template 结果, 重跑 alias.

% --- 保存 legacy backup (供审计 / 报告对比) ---
legacy_backup = struct( ...
    'u_c_pix',            local_safe_get(fr, 'u_c_pix',            NaN), ...
    'v_c_pix',            local_safe_get(fr, 'v_c_pix',            NaN), ...
    'sigma_center_u_pix', local_safe_get(fr, 'sigma_center_u_pix', NaN), ...
    'sigma_center_v_pix', local_safe_get(fr, 'sigma_center_v_pix', NaN), ...
    'qc_pass',            logical(local_safe_get(fr, 'qc_pass',    false)), ...
    'qc_reason',          char(local_safe_get(fr, 'qc_reason',     '')));

% --- 替换 6 个 legacy 主字段 ---
fr.u_c_pix            = template_result.u_fit_pix;
fr.v_c_pix            = template_result.v_fit_pix;
fr.sigma_center_u_pix = template_result.sigma_used_u_pix;
fr.sigma_center_v_pix = template_result.sigma_used_v_pix;
fr.qc_pass            = true;
fr.qc_reason          = 'template_primary_ok';

% --- 重跑 alias 三件套 让派生字段 (err_*, u_fit_pix, sigma_used_*,
%     algorithm_qc_*) 与新主字段一致 ---
fr = add_fit_alias_fields(fr);
fr = add_algorithm_qc_alias_fields(fr);

% --- 在 diagnostics.template 上标注替换 (struct array 字段一致性: 同一
%     pattern run 内所有 frame 要么全替换要么全不替换, 不存在 per-frame
%     异构) ---
fr.diagnostics.template.primary_replaced = true;
fr.diagnostics.template.legacy_backup    = legacy_backup;

end


function v = local_safe_get(s, name, default_val)
if isstruct(s) && isfield(s, name)
    v = s.(name);
else
    v = default_val;
end
end
