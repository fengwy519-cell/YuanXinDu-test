function fres = per_feature_round(zpoint_results, test_mode_str, cfg)
% per_feature_round  把多 z 点的均值中心做线性拟合, 反算远心度斜率
%
% 用法:
%   fres = per_feature_round(zpoint_results, 'object', cfg);
%
% 输入:
%   zpoint_results    struct array, 每点来自 per_zpoint, 还需含:
%                       z_nominal_mm, z_actual_mm
%   test_mode_str     char, 'object' | 'image'
%   cfg               struct, 来自 cfg_default
%
% 输出 fres struct, 含:
%   - 分组字段: zone_id_str, feature_id, round_id, test_mode_str
%   - 斜率: k_x_pix_per_mm, k_y_pix_per_mm
%   - 斜率不确定度: u_kx_pix_per_mm, u_ky_pix_per_mm
%   - 残差: rms_resid_u_pix, rms_resid_v_pix, max_abs_resid_*
%   - chi2_red_u, chi2_red_v
%   - 远心度: theta_x_raw_mrad, theta_y_raw_mrad, theta_raw_mrad
%   - 拟合曲线: u_fitted_pix, v_fitted_pix
%   - 统计: z_used_mm, Szz_used_mm2, N_z_used, z_balance_warning
%   - qc_pass, qc_reason
%
% 算法步骤 (WLS 严格按顺序):
%   (1) 拷贝分组字段
%   (2) 删除 zpoint qc fail
%   (3) 提取 z, u_mean, v_mean, sigma_u_wls, sigma_v_wls
%   (4) NaN 删除
%   (5) N_z 检查
%   (6) z 分布 warning
%   (7) sigma floor
%   (8) WLS for u (QR + external scatter scaling, 禁 inv)
%   (9) WLS for v
%   (10) 残差 QC
%   (11) 远心度换算 (test_mode 选公式)
%   (12) 拟合曲线
%
% v0.1.1 核心:
%   - 不用 inv(): cov_beta = R \ (R' \ I), beta = R \ (Q' * yw)
%   - external scatter scaling: cov *= max(1, chi2_red)
%   - chi2_red > 5 时 warning, 不 fail

% ---------- (1) 拷贝分组字段 ----------
if isempty(zpoint_results)
    error('per_feature_round:empty_input', 'zpoint_results is empty');
end

assert(any(strcmp(test_mode_str, {'object', 'image'})), ...
    'per_feature_round:bad_mode', 'test_mode_str must be ''object'' or ''image''');

fres = struct();
fres.zone_id_str    = zpoint_results(1).zone_id_str;
fres.feature_id     = zpoint_results(1).feature_id;
fres.round_id       = zpoint_results(1).round_id;
fres.test_mode_str  = test_mode_str;

% ---------- (2) 删除 zpoint qc fail ----------
qc_ok = false(numel(zpoint_results), 1);
for i = 1:numel(zpoint_results)
    qc_ok(i) = logical(zpoint_results(i).qc_pass);
end
zr_ok = zpoint_results(qc_ok);

if isempty(zr_ok)
    fres = fill_fres_defaults(fres);
    fres.N_z_used = 0;
    fres.qc_pass = false;
    fres.qc_reason = 'no_zpoints_qc_pass';
    fres.algorithm_qc_pass   = false;
    fres.algorithm_qc_reason = fres.qc_reason;
    return;
end

% ---------- (3) 提取 ----------
nz = numel(zr_ok);
z_mm    = zeros(nz, 1);
u_mean  = zeros(nz, 1);
v_mean  = zeros(nz, 1);
sigma_u = zeros(nz, 1);
sigma_v = zeros(nz, 1);
% Task 1: truth 列 (缺字段时 isfield 兜底; test_per_feature_round.make_zpoints_linear
% 手工构造的 zres 不含 has_truth/u_true_pix, 此时全部 NaN, 不报错)
u_true_z = NaN(nz, 1);
v_true_z = NaN(nz, 1);
has_truth_z = false(nz, 1);
for i = 1:nz
    z_mm(i)    = zr_ok(i).z_actual_mm;
    u_mean(i)  = zr_ok(i).u_mean_pix;
    v_mean(i)  = zr_ok(i).v_mean_pix;
    sigma_u(i) = zr_ok(i).sigma_u_mean_wls_pix;
    sigma_v(i) = zr_ok(i).sigma_v_mean_wls_pix;
    if isfield(zr_ok(i), 'has_truth') && zr_ok(i).has_truth
        has_truth_z(i) = true;
        if isfield(zr_ok(i), 'u_true_pix'), u_true_z(i) = zr_ok(i).u_true_pix; end
        if isfield(zr_ok(i), 'v_true_pix'), v_true_z(i) = zr_ok(i).v_true_pix; end
    end
end

% ---------- (4) NaN 删除 (在 sigma floor 之前) ----------
nan_mask = isnan(z_mm) | isnan(u_mean) | isnan(v_mean) | ...
           isnan(sigma_u) | isnan(sigma_v);
z_mm(nan_mask)    = [];
u_mean(nan_mask)  = [];
v_mean(nan_mask)  = [];
sigma_u(nan_mask) = [];
sigma_v(nan_mask) = [];
% Task 1: truth 列对齐删除 (mask 与 z_mm 长度同步)
u_true_z(nan_mask)    = [];
v_true_z(nan_mask)    = [];
has_truth_z(nan_mask) = [];

N_z_used = numel(z_mm);

% ---------- (5) N_z 检查 ----------
if N_z_used < cfg.N_z_min
    fres = fill_fres_defaults(fres);
    fres.N_z_used = N_z_used;
    fres.qc_pass = false;
    fres.qc_reason = sprintf('too_few_zpoints:%d', N_z_used);
    fres.algorithm_qc_pass   = false;
    fres.algorithm_qc_reason = fres.qc_reason;
    return;
end

% ---------- (6) z 分布 warning ----------
n_neg = sum(z_mm < 0);
n_pos = sum(z_mm > 0);
if n_neg < 2 || n_pos < 2
    z_balance_warning = true;
else
    z_balance_warning = false;
end

% ---------- (7) sigma floor (在 w_sqrt 计算前) ----------
sigma_u = max(sigma_u, cfg.sigma_floor_pix);
sigma_v = max(sigma_v, cfg.sigma_floor_pix);

% ---------- (8) WLS for u ----------
[k_x, u_kx, rms_u, max_u, chi2_red_u, fail_u, fail_reason_u, resid_u_pix] = ...
    wls_qr_fit(z_mm, u_mean, sigma_u, cfg);

% ---------- (9) WLS for v ----------
[k_y, u_ky, rms_v, max_v, chi2_red_v, fail_v, fail_reason_v, resid_v_pix] = ...
    wls_qr_fit(z_mm, v_mean, sigma_v, cfg);

if fail_u || fail_v
    fres = fill_fres_defaults(fres);
    fres.N_z_used = N_z_used;
    fres.z_balance_warning = z_balance_warning;
    fres.qc_pass = false;
    fres.qc_reason = sprintf('wls_failed:u=%s,v=%s', fail_reason_u, fail_reason_v);
    fres.algorithm_qc_pass   = false;
    fres.algorithm_qc_reason = fres.qc_reason;
    return;
end

% ---------- (10) 残差 QC ----------
qc_pass = true;
qc_reason = 'ok';
if rms_u > cfg.rms_resid_gate_pix || rms_v > cfg.rms_resid_gate_pix
    qc_pass = false;
    qc_reason = sprintf('rms_too_large:u=%.4f,v=%.4f', rms_u, rms_v);
elseif max_u > cfg.max_resid_gate_pix || max_v > cfg.max_resid_gate_pix
    qc_pass = false;
    qc_reason = sprintf('max_resid_too_large:u=%.4f,v=%.4f', max_u, max_v);
end

% ---------- (11) 远心度换算 (核心公式) ----------
% 灵敏度 sens 将 k (pix/mm) 转换为 θ (mrad), 量纲上利用 1 μm/mm = 1 mrad:
%   object-side: θ_x_obj_mrad = (p_um_per_pix / M) × k_x_pix_per_mm
%   image-side : θ_x_img_mrad =  p_um_per_pix       × k_x_pix_per_mm
% M=-1 时 object 模式 sens 为负, 但 θ 符号反映物理方向, 不需取绝对值.
switch test_mode_str
    case 'object'
        sens = cfg.p_um_per_pix / cfg.M_dimless;
    case 'image'
        sens = cfg.p_um_per_pix;
end
theta_x_raw_mrad = sens * k_x;
theta_y_raw_mrad = sens * k_y;
% θ_raw 是 (θ_x, θ_y) 的矢量幅值, 用于后续与 spec/不确定度比较
theta_raw_mrad = hypot(theta_x_raw_mrad, theta_y_raw_mrad);

Szz_used_mm2 = sum((z_mm - mean(z_mm)).^2);

% ---------- (12) 拟合曲线 ----------
% u_fit = beta0_u + beta1_u * z;  这里用 u_mean - resid 重构, 更直接
u_fitted_pix = u_mean - resid_u_pix;
v_fitted_pix = v_mean - resid_v_pix;

% ---------- (13) Task 1: truth 斜率/角度 + error + uncertainty alias ----------
% 仅在 *所有* 保留 zres 都有 truth 时认为本 fres 有 truth.
% truth-WLS 是等权拟合, 不参与主 WLS (k_x/k_y) 的计算, 只填 diagnostics 字段.
fres_has_truth = ~isempty(has_truth_z) && all(has_truth_z) ...
              && all(isfinite(u_true_z)) && all(isfinite(v_true_z));

if fres_has_truth
    [k_x_truth, k_y_truth, ok_truth, truth_fail_reason] = ...
        fit_truth_slope_equal_weight(z_mm, u_true_z, v_true_z, cfg);
    if ok_truth
        theta_x_truth_mrad = sens * k_x_truth;
        theta_y_truth_mrad = sens * k_y_truth;
        theta_truth_mrad   = hypot(theta_x_truth_mrad, theta_y_truth_mrad);
        err_theta_x_mrad   = theta_x_raw_mrad - theta_x_truth_mrad;
        err_theta_y_mrad   = theta_y_raw_mrad - theta_y_truth_mrad;
        err_theta_mrad     = theta_raw_mrad   - theta_truth_mrad;
        truth_source_str   = 'zpoint_truth_wls';
    else
        % 真值存在但 WLS 失败 (z 不多样 / 病态), 退化为无 truth 信息
        fres_has_truth = false;
        k_x_truth = NaN; k_y_truth = NaN;
        theta_x_truth_mrad = NaN; theta_y_truth_mrad = NaN; theta_truth_mrad = NaN;
        err_theta_x_mrad = NaN; err_theta_y_mrad = NaN; err_theta_mrad = NaN;
        truth_source_str = sprintf('truth_wls_failed:%s', truth_fail_reason);
    end
else
    k_x_truth = NaN; k_y_truth = NaN;
    theta_x_truth_mrad = NaN; theta_y_truth_mrad = NaN; theta_truth_mrad = NaN;
    err_theta_x_mrad = NaN; err_theta_y_mrad = NaN; err_theta_mrad = NaN;
    truth_source_str = 'none';
end

% Task 1 uncertainty alias:
%   U_centroid / U_wls  : 由 u_kx (斜率不确定度, 已含 chi2_red external scaling) 派生.
%                          二者在 Task 1 等同 (centroid + WLS scatter 混在一起),
%                          Task 4+ 引入 sigma_components 分解后才能严格区分.
%   U_model             : NaN (Task 6 LUT 建立后填)
%   U_total_k2          : NaN (Task 7 由 compute_uncertainty_raw 合成 k=2 后填到这里)
U_theta_x_centroid_mrad = abs(u_kx * sens);
U_theta_y_centroid_mrad = abs(u_ky * sens);
U_theta_x_wls_mrad      = U_theta_x_centroid_mrad;
U_theta_y_wls_mrad      = U_theta_y_centroid_mrad;

% ---------- 输出 ----------
fres.k_x_pix_per_mm           = k_x;
fres.k_y_pix_per_mm           = k_y;
fres.u_kx_pix_per_mm          = u_kx;
fres.u_ky_pix_per_mm          = u_ky;
fres.rms_resid_u_pix          = rms_u;
fres.rms_resid_v_pix          = rms_v;
fres.max_abs_resid_u_pix      = max_u;
fres.max_abs_resid_v_pix      = max_v;
fres.chi2_red_u               = chi2_red_u;
fres.chi2_red_v               = chi2_red_v;
fres.theta_x_raw_mrad         = theta_x_raw_mrad;
fres.theta_y_raw_mrad         = theta_y_raw_mrad;
fres.theta_raw_mrad           = theta_raw_mrad;
fres.z_used_mm                = z_mm;
fres.Szz_used_mm2             = Szz_used_mm2;
fres.N_z_used                 = N_z_used;
fres.z_balance_warning        = z_balance_warning;
fres.u_mean_used_pix          = u_mean;
fres.v_mean_used_pix          = v_mean;
fres.u_fitted_pix             = u_fitted_pix;
fres.v_fitted_pix             = v_fitted_pix;
fres.resid_u_pix              = resid_u_pix;
fres.resid_v_pix              = resid_v_pix;
fres.qc_pass                  = qc_pass;
fres.qc_reason                = qc_reason;

% Task 1: theta_fit alias (语义化命名, 与未来 'theta_template_fit_mrad' 对齐)
fres.theta_x_fit_mrad         = theta_x_raw_mrad;
fres.theta_y_fit_mrad         = theta_y_raw_mrad;
fres.theta_fit_mrad           = theta_raw_mrad;

% Task 1: truth 字段
fres.has_truth                = fres_has_truth;
fres.k_x_truth_pix_per_mm     = k_x_truth;
fres.k_y_truth_pix_per_mm     = k_y_truth;
fres.theta_x_truth_mrad       = theta_x_truth_mrad;
fres.theta_y_truth_mrad       = theta_y_truth_mrad;
fres.theta_truth_mrad         = theta_truth_mrad;
fres.theta_truth_source       = truth_source_str;
fres.err_theta_x_mrad         = err_theta_x_mrad;
fres.err_theta_y_mrad         = err_theta_y_mrad;
fres.err_theta_mrad           = err_theta_mrad;

% Task 1: U_theta alias (centroid/wls 等同, model/total_k2 暂 NaN, 见上文)
fres.U_theta_x_centroid_mrad  = U_theta_x_centroid_mrad;
fres.U_theta_y_centroid_mrad  = U_theta_y_centroid_mrad;
fres.U_theta_x_model_mrad     = NaN;
fres.U_theta_y_model_mrad     = NaN;
fres.U_theta_x_wls_mrad       = U_theta_x_wls_mrad;
fres.U_theta_y_wls_mrad       = U_theta_y_wls_mrad;
fres.U_theta_x_total_k2_mrad  = NaN;
fres.U_theta_y_total_k2_mrad  = NaN;

% Task 1: algorithm_qc alias
fres.algorithm_qc_pass        = logical(qc_pass);
fres.algorithm_qc_reason      = char(qc_reason);
fres.algorithm_qc_stage       = 'legacy_alias';

end


% =========================================
%  辅助函数
% =========================================
function fres = fill_fres_defaults(fres)
% 给 qc fail 的 fres 填默认 NaN 值 (含 Task 1 新增字段, 保证 struct array 一致)
fres.k_x_pix_per_mm           = NaN;
fres.k_y_pix_per_mm           = NaN;
fres.u_kx_pix_per_mm          = NaN;
fres.u_ky_pix_per_mm          = NaN;
fres.rms_resid_u_pix          = NaN;
fres.rms_resid_v_pix          = NaN;
fres.max_abs_resid_u_pix      = NaN;
fres.max_abs_resid_v_pix      = NaN;
fres.chi2_red_u               = NaN;
fres.chi2_red_v               = NaN;
fres.theta_x_raw_mrad         = NaN;
fres.theta_y_raw_mrad         = NaN;
fres.theta_raw_mrad           = NaN;
fres.z_used_mm                = [];
fres.Szz_used_mm2             = NaN;
fres.N_z_used                 = 0;
fres.z_balance_warning        = false;
fres.u_mean_used_pix          = [];
fres.v_mean_used_pix          = [];
fres.u_fitted_pix             = [];
fres.v_fitted_pix             = [];
fres.resid_u_pix              = [];
fres.resid_v_pix              = [];

% Task 1: theta_fit alias / truth / U_theta / algorithm_qc 字段
fres.theta_x_fit_mrad         = NaN;
fres.theta_y_fit_mrad         = NaN;
fres.theta_fit_mrad           = NaN;
fres.has_truth                = false;
fres.k_x_truth_pix_per_mm     = NaN;
fres.k_y_truth_pix_per_mm     = NaN;
fres.theta_x_truth_mrad       = NaN;
fres.theta_y_truth_mrad       = NaN;
fres.theta_truth_mrad         = NaN;
fres.theta_truth_source       = 'none';
fres.err_theta_x_mrad         = NaN;
fres.err_theta_y_mrad         = NaN;
fres.err_theta_mrad           = NaN;
fres.U_theta_x_centroid_mrad  = NaN;
fres.U_theta_y_centroid_mrad  = NaN;
fres.U_theta_x_model_mrad     = NaN;
fres.U_theta_y_model_mrad     = NaN;
fres.U_theta_x_wls_mrad       = NaN;
fres.U_theta_y_wls_mrad       = NaN;
fres.U_theta_x_total_k2_mrad  = NaN;
fres.U_theta_y_total_k2_mrad  = NaN;
fres.algorithm_qc_pass        = false;
fres.algorithm_qc_reason      = '';
fres.algorithm_qc_stage       = 'legacy_alias';
end


function [k, u_k, rms_res, max_res, chi2_red, failed, fail_reason, resid_pix] = ...
    wls_qr_fit(z_mm, y_pix, sigma_y_pix, cfg)
% WLS 线性拟合 y = beta0 + beta1*z, 输出斜率 beta1=k 及不确定度
%
% v0.1.1 WLS 严格执行顺序:
%   1. NaN 已在调用方删除
%   2. sigma floor 已在调用方应用
%   3. 计算 w_sqrt = 1 ./ sigma
%   4. QR 分解 Xw = Q*R
%   5. 检查 rcond(R)
%   6. beta = R \ (Q' * yw)        % 禁 inv
%   7. chi2_red 计算
%   8. cov = R \ (R' \ I) * max(1, chi2_red)  % external scatter scaling
%   9. u_k = sqrt(cov(2,2))
%
% 禁用 inv(): 所有线性求解用左除 / QR.

failed = false;
fail_reason = 'ok';
resid_pix = NaN(size(y_pix));

% ---- 3. 加权设计矩阵 ----
% 防御: sigma 应已大于 cfg.sigma_floor_pix
if any(sigma_y_pix <= 0)
    failed = true;
    fail_reason = 'non_positive_sigma';
    k = NaN; u_k = NaN; rms_res = NaN; max_res = NaN; chi2_red = NaN;
    return;
end

w_sqrt = 1 ./ sigma_y_pix;
n = numel(z_mm);
if n < 3
    failed = true;
    fail_reason = sprintf('too_few_points_for_qr:%d', n);
    k = NaN; u_k = NaN; rms_res = NaN; max_res = NaN; chi2_red = NaN;
    return;
end

X  = [ones(n, 1), z_mm];
yw = y_pix .* w_sqrt;
Xw = X    .* w_sqrt;

% ---- 4. QR ----
[Q, R] = qr(Xw, 0);

% ---- 5. rcond ----
if rcond(R) < cfg.fit_qr_rcond_min
    failed = true;
    fail_reason = 'ill_conditioned_R';
    k = NaN; u_k = NaN; rms_res = NaN; max_res = NaN; chi2_red = NaN;
    return;
end

% ---- 6. 解 beta (禁 inv, 用左除) ----
beta = R \ (Q' * yw);

% ---- 残差 ----
resid_pix = y_pix - X * beta;
rms_res = sqrt(mean(resid_pix.^2));
max_res = max(abs(resid_pix));

% ---- 7. chi2_red ----
%   chi2 = sum( (resid * w_sqrt)^2 )  = sum( (resid/sigma)^2 )
%   chi2_red = chi2 / (n - p), p=2 参数
chi2_red = sum((resid_pix .* w_sqrt).^2) / max(1, n - 2);
if chi2_red > cfg.chi2_red_warning_threshold
    warning('wls_qr_fit:large_chi2', ...
        'chi2_red = %.2f exceeds threshold %.2f', ...
        chi2_red, cfg.chi2_red_warning_threshold);
end

% ---- 8. 协方差 (禁 inv) ----
%   cov_unscaled = (Xw' * Xw)^-1 = (R' * R)^-1 = R \ (R' \ I)
%   解释: 设 A = R'*R, 求 A^-1*B. 先 R'*Y = B 解 Y, 再 R*Z = Y 解 Z. Z = A^-1*B.
% external scatter scaling: 若 chi2_red > 1, 说明误差棒被低估, 乘 chi2_red 放大方差;
% chi2_red < 1 时不缩小 (保守, 不夸大精度), 故用 max(1, chi2_red).
I_p = eye(size(R, 2));
cov_beta_unscaled = R \ (R' \ I_p);
scale_factor = max(1, chi2_red);
cov_beta = cov_beta_unscaled * scale_factor;

% ---- 9. 输出 ----
k   = beta(2);
u_k = sqrt(max(cov_beta(2, 2), 0));   % 防数值噪声造成负 var

end
