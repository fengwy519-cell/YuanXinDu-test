function frame_result = add_fit_alias_fields(frame_result)
% add_fit_alias_fields  (Task 1) 给 frame_result 添加 fit/sigma/error alias 字段
%
% 用法:
%   frame_result = add_fit_alias_fields(frame_result);
%
% 输入:
%   frame_result   struct, 由 fit_feature_center 返回. 通常已含:
%                    .u_c_pix, .v_c_pix,
%                    .sigma_center_u_pix, .sigma_center_v_pix.
%                  缺失时本函数自动用 NaN 兜底, 不报错.
%   建议在调用本函数之前先调 attach_truth_snapshot, 以便本函数计算 err_*.
%
% 输出 frame_result 新增字段 (Task 1 alias-only):
%   .u_fit_pix              = u_c_pix                (NaN if missing)
%   .v_fit_pix              = v_c_pix
%   .sigma_used_u_pix       = sigma_center_u_pix     (Task 4 起替换为真正的 conservative sigma)
%   .sigma_used_v_pix       = sigma_center_v_pix
%   .sigma_fit_u_pix        = sigma_center_u_pix     (Task 1 legacy alias)
%   .sigma_fit_v_pix        = sigma_center_v_pix
%   .sigma_model_u_pix      = NaN                    (Task 6 LUT 建立后填)
%   .sigma_model_v_pix      = NaN
%   .sigma_mc_floor_u_pix   = NaN                    (Task 5 MC 建立后填)
%   .sigma_mc_floor_v_pix   = NaN
%   .kappa_u                = NaN                    (Task 5 coverage calibration 后填)
%   .kappa_v                = NaN
%   .sigma_components_mode  = 'legacy_alias'         (Task 4+ 升级为 'template_lut' 等)
%
%   .err_u_pix              = u_fit_pix - u_true_pix (NaN 若无 truth)
%   .err_v_pix              = v_fit_pix - v_true_pix
%   .err_r_pix              = hypot(err_u_pix, err_v_pix)
%
% 设计要点 (Task 1 alias-only 策略):
%   1. 不修改任何原有字段 (u_c_pix / v_c_pix / sigma_center_* / qc_* 保留);
%   2. 不在此填入 model / mc_floor / kappa 的虚假数值; NaN 表示 "Task 1 阶段未估计";
%   3. sigma_used 暂时等于 sigma_center (Task 4 起按 max(kappa*sigma_fit, ...) 升级);
%   4. err_* 需要 attach_truth_snapshot 先填好 has_truth/u_true_pix/v_true_pix;
%   5. 所有分支都输出完整字段集合, 保证 struct array concat 不报错.

if ~isstruct(frame_result)
    error('add_fit_alias_fields:invalid', 'frame_result must be a struct');
end

% --- 安全提取 fit 数值 (缺字段时 NaN, 不报错) ---
u_c  = safe_get(frame_result, 'u_c_pix',            NaN);
v_c  = safe_get(frame_result, 'v_c_pix',            NaN);
s_u  = safe_get(frame_result, 'sigma_center_u_pix', NaN);
s_v  = safe_get(frame_result, 'sigma_center_v_pix', NaN);

% --- fit alias ---
frame_result.u_fit_pix = u_c;
frame_result.v_fit_pix = v_c;

% --- sigma 分量 (Task 1 阶段全部是 legacy alias 或 NaN) ---
frame_result.sigma_fit_u_pix       = s_u;
frame_result.sigma_fit_v_pix       = s_v;
frame_result.sigma_model_u_pix     = NaN;
frame_result.sigma_model_v_pix     = NaN;
frame_result.sigma_mc_floor_u_pix  = NaN;
frame_result.sigma_mc_floor_v_pix  = NaN;
frame_result.kappa_u               = NaN;
frame_result.kappa_v               = NaN;
frame_result.sigma_used_u_pix      = s_u;
frame_result.sigma_used_v_pix      = s_v;
frame_result.sigma_components_mode = 'legacy_alias';

% --- err 字段 (依赖 attach_truth_snapshot 先注入) ---
has_truth = safe_get(frame_result, 'has_truth',  false);
u_true    = safe_get(frame_result, 'u_true_pix', NaN);
v_true    = safe_get(frame_result, 'v_true_pix', NaN);

if has_truth && isfinite(u_true) && isfinite(v_true) ...
        && isfinite(u_c) && isfinite(v_c)
    err_u = u_c - u_true;
    err_v = v_c - v_true;
    err_r = hypot(err_u, err_v);
else
    err_u = NaN;
    err_v = NaN;
    err_r = NaN;
end
frame_result.err_u_pix = err_u;
frame_result.err_v_pix = err_v;
frame_result.err_r_pix = err_r;

end


% ==========================================================
function v = safe_get(s, name, default)
% 不存在字段时返回 default, 不报错
if isfield(s, name)
    v = s.(name);
else
    v = default;
end
end
