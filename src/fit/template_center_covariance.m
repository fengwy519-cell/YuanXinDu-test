function cov = template_center_covariance(theta_hat, alpha_hat, T_full, ...
                                            residual, ctx, opts)
% template_center_covariance  (Task 4A) 模板拟合中心 (u_c, v_c) 的 2×2 协方差
%
% 用法:
%   cov = template_center_covariance(theta_hat, alpha_hat, T_full, r, ctx);
%   cov = template_center_covariance(..., struct('jacobian_mode', 'analytic'));
%
% 输入:
%   theta_hat   [2 × 1] 拟合中心 [u_c; v_c] (image pix, 1-based)
%   alpha_hat   [4 × 1] 线性 nuisance [b0; bu; bv; a] (a > 0 即暗特征振幅)
%   T_full      [N_win × N_win] 在 θ_hat 处渲染的模板 (供解析 Jacobian)
%   residual    [n × 1] 残差向量 (= A*alpha - I 在 θ_hat 处, n = 活动像素数)
%   ctx         fit_template_center 的 ctx (含 u_pix/v_pix/mask_lin_idx/...)
%   opts        (可选) struct:
%                 .jacobian_mode  'analytic' (默认) | 'fd' | 'both'
%                                  'both' = 用解析做主路径, 同时调 FD 做交叉校验
%                 .fd_step_pix    FD 步长 (默认 0.5, 仅 fd / both 模式)
%                 .rcond_min      2×2 G 矩阵 rcond 阈值 (默认 1e-10)
%                 .abs_obs_min    J_θ_⊥ 最大幅值 / J_η 最大幅值 比阈值 (默认 1e-6)
%                                  低于则 low_observability=true (绝对观测度不足,
%                                  典型场景: 平坦图像导致 a≈0 → J_θ≈0)
%                  rcond_min / abs_obs_min 任一触发都置 low_obs=true, Σ = Inf
%
% 输出:
%   cov   struct:
%     .sigma_center_u_pix       sqrt(Σ_θ(1,1))  — 主输出
%     .sigma_center_v_pix       sqrt(Σ_θ(2,2))
%     .Sigma_center_pix2        [2×2] 中心协方差矩阵 (pix²)
%     .sigma_residual_DN        sqrt(σ̂² = ||r||² / dof)
%     .dof                      n - 6 (6 = 4 nuisance + 2 center)
%     .n_pixels_used            n
%     .rcond_G                  Schur complement 后 2×2 G 矩阵的 rcond
%     .low_observability        bool, G 矩阵秩亏 (rcond_G < rcond_min)
%     .jacobian_mode            实际用的 mode ('analytic' | 'fd' | 'both')
%     .gradT_u_norm             norm(∂T/∂u_c) 在活动像素上 (诊断)
%     .gradT_v_norm             norm(∂T/∂v_c)
%     .jacobian_fd_vs_analytic  (仅 'both' 模式) struct, 相对 L2 差异:
%                                 .u_rel_diff, .v_rel_diff
%
% 算法 (variable projection 后的 Schur complement, 禁 inv):
%
%   观测模型 (在 θ_hat 处线性化):
%     μ_i(θ, η) = b0 + bu·Δu_i + bv·Δv_i - a·T_i(θ),   Δu_i = u_i - u_c
%
%   Jacobian:
%     J_η = ∂μ/∂η = [1, Δu, Δv, -T]              (n × 4)
%     J_θ = ∂μ/∂θ = [-bu - a·∂T/∂u_c,
%                    -bv - a·∂T/∂v_c]            (n × 2)
%
%   ∂T/∂u_c 通过平移不变性算 (analytic, 见 template_jacobian_center_analytic)
%   或 FD (template_jacobian_center_fd).
%
%   Schur complement (把 η 投影出):
%     J_θ_⊥ = J_θ - J_η · ((J_η' J_η) \ (J_η' J_θ))
%     G     = J_θ_⊥' · J_θ_⊥                     (2 × 2)
%     σ̂²    = ||r||² / (n - 6)                   (homoskedastic 噪声估计)
%     Σ_θ   = σ̂² · G^-1                           (用 backslash, 禁 inv)
%
%   病态: rcond(G) < opts.rcond_min 时输出 low_observability=true, Σ_θ = Inf.
%
% 设计:
%   - 不显式调 inv(), 全部走 \ + QR-friendly 操作 (test_no_inv_usage 守护)
%   - opts.jacobian_mode 默认 'analytic' (cheap), 'fd' 作 fallback, 'both' 用于
%     单元测试 + 集成调试
%   - σ̂² 用样本残差方差; Task 4B/5 后可切换到 sigma_used = max(...) 路径
%   - 输出字段名 sigma_center_*_pix 与 legacy fit (fit_concentric_center) 对齐

if nargin < 6 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'jacobian_mode'), opts.jacobian_mode = 'analytic'; end
if ~isfield(opts, 'fd_step_pix'),   opts.fd_step_pix   = 0.5;        end
if ~isfield(opts, 'rcond_min'),     opts.rcond_min     = 1e-10;      end
if ~isfield(opts, 'abs_obs_min'),   opts.abs_obs_min   = 1e-6;       end

theta_hat = theta_hat(:);
alpha_hat = alpha_hat(:);
assert(numel(theta_hat) == 2, 'template_center_covariance: theta_hat must be 2x1');
assert(numel(alpha_hat) == 4, 'template_center_covariance: alpha_hat must be 4x1');

mode = lower(char(opts.jacobian_mode));
assert(any(strcmp(mode, {'analytic', 'fd', 'both'})), ...
    'template_center_covariance: bad jacobian_mode = %s', mode);

% --- 1. Jacobian 计算 ---
fd_vs_analytic = struct('u_rel_diff', NaN, 'v_rel_diff', NaN);

switch mode
    case 'analytic'
        [gradT_u, gradT_v] = template_jacobian_center_analytic( ...
            T_full, ctx.mask_lin_idx);

    case 'fd'
        [gradT_u, gradT_v] = template_jacobian_center_fd( ...
            theta_hat, ctx, opts.fd_step_pix);

    case 'both'
        [gradT_u_a, gradT_v_a] = template_jacobian_center_analytic( ...
            T_full, ctx.mask_lin_idx);
        [gradT_u_f, gradT_v_f] = template_jacobian_center_fd( ...
            theta_hat, ctx, opts.fd_step_pix);
        gradT_u = gradT_u_a;   % 主路径用解析
        gradT_v = gradT_v_a;
        fd_vs_analytic.u_rel_diff = norm(gradT_u_a - gradT_u_f) ...
                                    / max(norm(gradT_u_a), eps);
        fd_vs_analytic.v_rel_diff = norm(gradT_v_a - gradT_v_f) ...
                                    / max(norm(gradT_v_a), eps);
end

% --- 2. J_θ, J_η ---
bu = alpha_hat(2);
bv = alpha_hat(3);
a  = alpha_hat(4);

J_theta = [-bu - a * gradT_u, -bv - a * gradT_v];   % n × 2

T_vec = T_full(ctx.mask_lin_idx);
du = ctx.u_pix - theta_hat(1);
dv = ctx.v_pix - theta_hat(2);
J_eta = [ones(numel(T_vec), 1), du, dv, -T_vec];    % n × 4

% --- 3. Schur complement (variable projection) ---
G_eta = J_eta' * J_eta;                              % 4 × 4
% backslash: 4×4 Cholesky / LU, 禁 inv. 若 G_eta 秩亏, MATLAB 会 warn 但
% 仍返回最小范数解; 这里我们继续, 后面 G 的 rcond 会捕获病态.
JtJ_eta_inv_JeJt_theta = G_eta \ (J_eta' * J_theta);  % 4 × 2
J_theta_perp = J_theta - J_eta * JtJ_eta_inv_JeJt_theta;
G = J_theta_perp' * J_theta_perp;                    % 2 × 2

% --- 4. σ̂² 估计 (homoskedastic 残差方差) ---
n = numel(residual);
p_total = 6;   % 4 nuisance + 2 center
dof = max(1, n - p_total);
sigma2 = sum(residual .^ 2) / dof;

% --- 5. Σ_θ = σ² · G^-1 (无 inv, 用 backslash); 双重观测度检查 ---
rcond_G = rcond(G);
% 绝对观测度: 即使 rcond 看不出问题, J_θ_⊥ 的绝对幅值也得够大才有意义
% (典型病态场景: 平坦图像 / 弱信号 → a≈0 → J_θ 全部数值噪声级别).
J_theta_perp_max = max(abs(J_theta_perp(:)));
J_eta_max        = max(abs(J_eta(:)));
abs_obs_ratio    = J_theta_perp_max / max(J_eta_max, eps);

if rcond_G > opts.rcond_min && abs_obs_ratio > opts.abs_obs_min
    Sigma = sigma2 * (G \ eye(2));
    low_obs = false;
else
    Sigma = Inf(2, 2);
    low_obs = true;
end

% --- 6. 打包 ---
cov = struct( ...
    'sigma_center_u_pix',  sqrt(max(0, Sigma(1, 1))), ...
    'sigma_center_v_pix',  sqrt(max(0, Sigma(2, 2))), ...
    'Sigma_center_pix2',   Sigma, ...
    'sigma_residual_DN',   sqrt(sigma2), ...
    'dof',                 dof, ...
    'n_pixels_used',       n, ...
    'rcond_G',             rcond_G, ...
    'abs_obs_ratio',       abs_obs_ratio, ...
    'low_observability',   low_obs, ...
    'jacobian_mode',       mode, ...
    'gradT_u_norm',        norm(gradT_u), ...
    'gradT_v_norm',        norm(gradT_v), ...
    'jacobian_fd_vs_analytic', fd_vs_analytic);

end
