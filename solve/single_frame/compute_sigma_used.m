function [sigma_used_u_pix, sigma_used_v_pix, components] = compute_sigma_used( ...
        sigma_fit_u_pix, sigma_fit_v_pix, lut, cfg)
% compute_sigma_used  (Task 4B) 把 fit 协方差 + LUT 分量合并为保守 sigma_used
%
% 用法:
%   [su, sv]     = compute_sigma_used(sigma_fit_u, sigma_fit_v, lut, cfg);
%   [su, sv, c]  = compute_sigma_used(..., lut, cfg);
%
% 输入:
%   sigma_fit_u_pix    template_center_covariance.sigma_center_u_pix
%                      (raw Hessian 派生, sqrt(Σ_θ(1,1)))
%   sigma_fit_v_pix    同
%   lut                lookup_template_uncertainty_lut 返回的 LUT entry,
%                      含 kappa_u/v, sigma_mc_floor_u/v_pix, sigma_model_u/v_pix
%   cfg                项目 cfg, 用 cfg.sigma_floor_pix (WLS 共享下限)
%
% 输出:
%   sigma_used_u_pix   sigma_used_u = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)
%   sigma_used_v_pix   同
%   components         struct, 完整分量诊断:
%                        .u.kappa_sigma_fit   κ_u · σ_fit_u
%                        .u.sigma_mc_floor    LUT 给出
%                        .u.sigma_model       LUT 给出
%                        .u.sigma_floor       cfg.sigma_floor_pix
%                        .u.dominant_str      'kappa_fit' | 'mc_floor' | 'model' | 'floor'
%                        .v.* 同
%                        .lut                 透传输入 (用于审计)
%
% 公式 (docs/archive/HANDOFF §5.2):
%   sigma_used_u = max(κ_u · σ_fit_u,
%                      σ_mc_floor_u,
%                      σ_model_u,
%                      σ_floor)
%
% 设计:
%   - 保守取 max — 任何分量过大都让 sigma_used 跟着大 (放大 → 不会低估);
%   - 不在这里加 PSF / pattern-aware 调整, 那是 LUT 的职责 (Task 5/6);
%   - 输出 components 给上层做诊断 / 报告 (哪个分量在 dominate);
%   - sigma_fit ≥ 0 或 NaN/Inf 都能正确传递 (low_observability 路径).
%
% 非负检查:
%   sigma_fit 是 sqrt(Σ对角) 应 ≥ 0; LUT 分量应 ≥ 0. 任何 < 0 输入会 assert.

% 兜底输入校验
assert(isscalar(sigma_fit_u_pix) && isscalar(sigma_fit_v_pix), ...
    'compute_sigma_used: sigma_fit_* must be scalar');
assert(~(sigma_fit_u_pix < 0) && ~(sigma_fit_v_pix < 0), ...
    'compute_sigma_used: sigma_fit_* must be non-negative (or NaN/Inf)');
assert(isstruct(lut) && all(isfield(lut, ...
    {'kappa_u','kappa_v','sigma_mc_floor_u_pix','sigma_mc_floor_v_pix', ...
     'sigma_model_u_pix','sigma_model_v_pix'})), ...
    'compute_sigma_used: lut missing required fields');

sigma_floor = 0;
if isfield(cfg, 'sigma_floor_pix')
    sigma_floor = cfg.sigma_floor_pix;
end

% --- u ---
ku_sf = lut.kappa_u * sigma_fit_u_pix;
mc_u  = lut.sigma_mc_floor_u_pix;
mo_u  = lut.sigma_model_u_pix;
% 对 NaN/Inf 鲁棒: max 自动跳过 NaN 即用 'omitnan'.
% sigma_fit=Inf (low_obs) 会让 ku_sf=Inf → max=Inf, 正是期望行为.
comps_u_arr = [ku_sf, mc_u, mo_u, sigma_floor];
[sigma_used_u_pix, idx_u] = max(comps_u_arr);
dom_u = dominant_label(idx_u);

% --- v ---
kv_sf = lut.kappa_v * sigma_fit_v_pix;
mc_v  = lut.sigma_mc_floor_v_pix;
mo_v  = lut.sigma_model_v_pix;
comps_v_arr = [kv_sf, mc_v, mo_v, sigma_floor];
[sigma_used_v_pix, idx_v] = max(comps_v_arr);
dom_v = dominant_label(idx_v);

components = struct( ...
    'u', struct( ...
        'kappa_sigma_fit', ku_sf, ...
        'sigma_mc_floor',  mc_u, ...
        'sigma_model',     mo_u, ...
        'sigma_floor',     sigma_floor, ...
        'dominant_str',    dom_u), ...
    'v', struct( ...
        'kappa_sigma_fit', kv_sf, ...
        'sigma_mc_floor',  mc_v, ...
        'sigma_model',     mo_v, ...
        'sigma_floor',     sigma_floor, ...
        'dominant_str',    dom_v), ...
    'lut', lut);

end


function s = dominant_label(idx)
labels = {'kappa_fit', 'mc_floor', 'model', 'floor'};
if idx >= 1 && idx <= numel(labels)
    s = labels{idx};
else
    s = 'unknown';
end
end
