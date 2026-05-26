function fr = attach_template_shadow_fit(fr, patch, feature_spec, cfg, ...
                                          z_mm, u_init_pix, v_init_pix)
% attach_template_shadow_fit  (Task 3) 把 template centroid fit 挂到 fr.diagnostics.template
%
% 用法 (在 run_pattern_telecentricity 主循环, 三件套 alias 之后调用):
%   fr = attach_template_shadow_fit(fr, patch, feature_spec, cfg, z, u_init, v_init);
%
% 行为:
%   cfg.estimator_mode == 'legacy' (默认):
%       no-op, 直接返回 fr (零开销, legacy 路径完全 dormant).
%
%   cfg.estimator_mode == 'template_shadow' | 'template_primary':
%       1. 调 fit_template_center(patch.I_DN, feature_spec, u_init, v_init, z, cfg);
%       2. 把结果挂到 fr.diagnostics.template (新增子字段, 不动 fr 顶层字段);
%       3. 异常 try/catch 兜底: 失败时填 success=false stub, 不让 template 路径
%          崩到 legacy.
%
%   Task 3 阶段 'template_primary' 行为与 'template_shadow' 相同 — 模板结果仅作
%   诊断, **不替换** legacy 主 fr.u_c_pix / fr.sigma_center_*. Primary 替换
%   (按白名单 pattern 用模板结果改写主输出) 留 Task 4 完成 sigma_used / 协方差
%   后再开 (HANDOFF §4.5).
%
% 输入:
%   fr             单帧拟合结果 (来自 fit_feature_center, 含 fr.diagnostics)
%   patch          simulate_feature_patch 输出 (用 patch.I_DN)
%   feature_spec   build_feature_spec 输出
%   cfg            项目 cfg
%   z_mm           当前 z (mm), 透传给 fit_template_center 内部 compute_psf_sigma
%   u_init_pix     模板拟合初值中心 u (建议与 legacy fit 同初值: patch 几何中心)
%   v_init_pix     同
%
% 输出:
%   fr             顶层字段保持完全不变 (bit-exact); 仅在 shadow/primary 模式下
%                  fr.diagnostics 上新增 .template 子字段.
%
% 设计要点:
%   1. legacy 默认零侵入 — 验证 bit-exact 见 test_run_pattern_template_shadow.
%   2. 不修改 fr 任何已有字段, fr.u_c_pix / sigma_* / qc_* / err_* 全不变.
%   3. try/catch 包裹 fit_template_center, 任何异常都不影响 legacy 主流程.
%   4. struct array 字段一致性 (CONTEXT.md §8.4): 顶层 fr 字段未变, 嵌套
%      fr.diagnostics 内的字段允许 per-element 异构 (MATLAB struct array
%      允许嵌套字段不同).

if ~isfield(cfg, 'estimator_mode') || strcmp(cfg.estimator_mode, 'legacy')
    return;
end

% 防御: 确保 fr.diagnostics 存在 (legacy fit 的 fill_default_fields 已建)
if ~isfield(fr, 'diagnostics') || ~isstruct(fr.diagnostics)
    fr.diagnostics = struct();
end

try
    template_result = fit_template_center(patch.I_DN, feature_spec, ...
        u_init_pix, v_init_pix, z_mm, cfg);
catch ME
    % 不能让 template 异常崩 legacy. 填 success=false stub, 保留 error_id
    % 供后续审计.
    template_result = struct( ...
        'success',       false, ...
        'u_fit_pix',     NaN, ...
        'v_fit_pix',     NaN, ...
        'sigma_psf_pix', NaN, ...
        'z_mm',          z_mm, ...
        'error_id',      ME.identifier, ...
        'error_message', ME.message);
end

fr.diagnostics.template = template_result;

end
