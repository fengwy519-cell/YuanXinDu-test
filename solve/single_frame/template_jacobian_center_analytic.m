function [gradT_u_vec, gradT_v_vec, info] = template_jacobian_center_analytic( ...
        T_full, mask_lin_idx)
% template_jacobian_center_analytic  (Task 4A) 模板对中心 (u_c, v_c) 的解析 Jacobian
%
% 用法:
%   [gu, gv]       = template_jacobian_center_analytic(T_full, mask_lin_idx);
%   [gu, gv, info] = template_jacobian_center_analytic(T_full, mask_lin_idx);
%
% 输入:
%   T_full         [N_win × N_win] double, render_template_patch 在 θ_hat 处的输出
%   mask_lin_idx   [n × 1] 线性索引, 把 T_full 展平后挑出 fit 实际用的 n 个像素
%
% 输出:
%   gradT_u_vec    [n × 1] ∂T_i / ∂u_c  (在活动像素上)
%   gradT_v_vec    [n × 1] ∂T_i / ∂v_c
%   info           struct:
%                    .method   'central_diff_replicate'
%                    .full_shape  size(T_full)
%
% 算法 (廉价 + 精确):
%   平移不变性: T(u, v; u_c, v_c) = T_base(u - u_c, v - v_c), 因此
%     ∂T_i / ∂u_c = -∂T_i / ∂u_pixel    (符号取反)
%     ∂T_i / ∂v_c = -∂T_i / ∂v_pixel
%   像素方向梯度: 中心差分核 [-0.5, 0, 0.5] (u: 列方向, v: 行方向)
%   边界: 用复制 padding (avoids zero-pad bias at window edge).
%
% 设计:
%   - 一次模板渲染就够 (vs FD 路径要 4 次), 显著降低每次协方差计算开销.
%   - 与 FD 路径在 test_template_center_covariance T1 中相互校验.
%   - PSF 已经把 mask 抗锯齿边缘平滑了, 中心差分残余截断误差 ≪ σ_noise 级别.

[Nv, Nu] = size(T_full);

% --- u 方向 (列方向) 中心差分 + 复制边界 ---
T_u_pad = zeros(Nv, Nu + 2);
T_u_pad(:, 2:end-1) = T_full;
T_u_pad(:, 1)       = T_full(:, 1);       % left replicate
T_u_pad(:, end)     = T_full(:, end);     % right replicate
gradT_u_pixel = 0.5 * (T_u_pad(:, 3:end) - T_u_pad(:, 1:end-2));

% --- v 方向 (行方向) 中心差分 + 复制边界 ---
T_v_pad = zeros(Nv + 2, Nu);
T_v_pad(2:end-1, :) = T_full;
T_v_pad(1, :)       = T_full(1, :);
T_v_pad(end, :)     = T_full(end, :);
gradT_v_pixel = 0.5 * (T_v_pad(3:end, :) - T_v_pad(1:end-2, :));

% --- 平移不变性: ∂T/∂u_c = -∂T/∂u_pixel ---
gradT_u_vec = -gradT_u_pixel(mask_lin_idx);
gradT_v_vec = -gradT_v_pixel(mask_lin_idx);

info = struct( ...
    'method',     'central_diff_replicate', ...
    'full_shape', [Nv, Nu]);

end
