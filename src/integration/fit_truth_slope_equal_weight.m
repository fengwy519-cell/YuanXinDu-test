function [k_x_truth, k_y_truth, ok_truth, fail_reason] = ...
    fit_truth_slope_equal_weight(z_mm, u_true_pix, v_true_pix, cfg)
% fit_truth_slope_equal_weight  (Task 1) 仅供 diagnostics 的等权 truth WLS
%
% 用法:
%   [k_x_t, k_y_t, ok, reason] = fit_truth_slope_equal_weight(z, ut, vt, cfg)
%
% 目的:
%   仿真模式下, 已知每个 z 的真中心 (u_true, v_true), 对它们做线性拟合得到
%   truth 斜率 k_x_truth / k_y_truth, 用于:
%     1. 计算 theta_x_truth_mrad / theta_y_truth_mrad (per_feature_round 中)
%     2. 显示 err_theta = theta_fit - theta_truth
%
% 与主 WLS 的区别:
%   主 WLS (per_feature_round 内 wls_qr_fit) 用 sigma_*_mean_wls_pix 加权,
%   是对 *拟合结果* u_mean_pix 的回归. 本函数对 *真值* u_true_pix 做等权回归,
%   仿真器对每个 z 给出确定的 truth, 没有"测量不确定度"概念, 等权是正确做法.
%
%   本函数 *不参与* 主 WLS, 输出只进 fres.theta_*_truth_mrad / err_*. 主流程
%   的 k_x_pix_per_mm / theta_x_raw_mrad 仍由 per_feature_round 内部 wls_qr_fit
%   计算, 与 truth 无关.
%
% 输入:
%   z_mm           [n×1] z 位置 (mm)
%   u_true_pix     [n×1] 真中心 u (pix), 可含 NaN
%   v_true_pix     [n×1] 真中心 v (pix), 可含 NaN
%   cfg            struct, 用到 cfg.fit_qr_rcond_min
%
% 输出:
%   k_x_truth      标量, u 方向真斜率 (pix/mm); 失败时 NaN
%   k_y_truth      标量, v 方向真斜率 (pix/mm); 失败时 NaN
%   ok_truth       logical, true 表示 u/v 都成功
%   fail_reason    char, 'ok' 或失败原因
%
% 失败模式 (均返回 NaN 而非 error):
%   - 'no_points'                : 输入空
%   - 'too_few_after_nan'        : NaN 删除后少于 3 点
%   - 'z_not_diverse'            : z 全相同
%   - 'ill_conditioned_R'        : QR 病态
%
% 实现要点:
%   - QR + 左除, 禁用 inv()
%   - u/v 各自走相同的 QR, 任一失败则 ok_truth=false
%   - 同一组 z 在两次调用 (u/v) 间复用 QR 分解可省一次, 但代码可读性优先,
%     此处两次独立分解.

k_x_truth = NaN;
k_y_truth = NaN;
ok_truth = false;
fail_reason = 'ok';

% --- 基本形状 ---
z_mm       = z_mm(:);
u_true_pix = u_true_pix(:);
v_true_pix = v_true_pix(:);

n = numel(z_mm);
if n == 0 || numel(u_true_pix) ~= n || numel(v_true_pix) ~= n
    fail_reason = 'no_points';
    return;
end

% --- NaN 删除 (任一项 NaN 即丢弃该点) ---
nan_mask = isnan(z_mm) | isnan(u_true_pix) | isnan(v_true_pix);
z_mm(nan_mask)       = [];
u_true_pix(nan_mask) = [];
v_true_pix(nan_mask) = [];

n_ok = numel(z_mm);
if n_ok < 3
    fail_reason = sprintf('too_few_after_nan:%d', n_ok);
    return;
end

% --- z 多样性: 至少 2 个不同 z ---
if numel(unique(z_mm)) < 2
    fail_reason = 'z_not_diverse';
    return;
end

% --- QR (等权) ---
X = [ones(n_ok, 1), z_mm];
[Q, R] = qr(X, 0);

if size(R, 1) < 2 || rcond(R) < cfg.fit_qr_rcond_min
    fail_reason = 'ill_conditioned_R';
    return;
end

% --- 左除解斜率 (禁 inv) ---
beta_u = R \ (Q' * u_true_pix);
beta_v = R \ (Q' * v_true_pix);

k_x_truth = beta_u(2);
k_y_truth = beta_v(2);
ok_truth = isfinite(k_x_truth) && isfinite(k_y_truth);
if ~ok_truth
    fail_reason = 'non_finite_slope';
end

end
