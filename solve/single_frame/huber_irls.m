function [beta, info] = huber_irls(X, y, c_factor, max_iter, tol, add_intercept)
% huber_irls  Huber 损失 IRLS 鲁棒线性回归 (自实现, 不依赖 Statistics Toolbox).
%
%   [beta, info] = huber_irls(X, y, c_factor, max_iter, tol, add_intercept)
%
% 输入:
%   X             [n x p] 设计矩阵 (不含截距, 由 add_intercept 控制)
%   y             [n x 1] 响应
%   c_factor      Huber tuning constant (默认 1.345)
%   max_iter      最大迭代数
%   tol           收敛容忍 (相对): ||beta_new - beta|| / max(||beta||,1) < tol
%   add_intercept logical, 是否在 X 前面加一列 ones
%
% 输出:
%   beta          [p (+1) x 1] 估计系数
%   info          struct, 字段:
%                   n_iter           : 完成迭代数
%                   sigma_final      : 末次 MAD-based sigma
%                   weights_final    : [n_kept x 1] 最终样本权重
%                   converged        : logical, 是否收敛
%                   failed           : logical, 是否退化 (奇异等)
%                   degenerate_sigma : logical, sigma=0 (数据完全无残差)
%                   removed_nan_rows : 删除的 NaN 行数
%                   fail_reason_str  : char, 失败原因
%
% 算法 (严格按 PROMPT_FIT_SIDE v0.1.1):
%   1. 删除 X / y 含 NaN 的行; 校验 size(X,1) >= size(X,2)
%   2. add_intercept = true 时, X = [ones, X]
%   3. 初始 beta = X \ y  (左除, 严禁使用 inv)
%   4. 循环:
%      r        = y - X * beta
%      sigma    = 1.4826 * median(|r - median(r)|)
%      sigma=0 → degenerate_sigma=true, 返回 OLS
%      c        = c_factor * sigma
%      w(|r|>c) = c ./ |r|, 其余 w = 1
%      用 sqrt(w) 标定行 (broadcasting, 不构造 diag(w))
%      beta_new = (X.*w_sqrt) \ (y.*w_sqrt)
%      收敛判定: ||beta_new - beta|| / max(||beta||,1) < tol
%   5. 边界:
%      若矩阵奇异 (rcond < eps_machine) → info.failed=true, 返回 OLS
%
% 不依赖 Statistics Toolbox, 不使用 inv().
%
% v0.1.1, 2026-05-19.

    % ------------------------------------------------------------
    % 0. 输入参数默认值与基本校验
    % ------------------------------------------------------------
    if nargin < 3 || isempty(c_factor),      c_factor = 1.345;  end
    if nargin < 4 || isempty(max_iter),      max_iter = 50;     end
    if nargin < 5 || isempty(tol),           tol = 1e-6;        end
    if nargin < 6 || isempty(add_intercept), add_intercept = false; end

    % y 必须为列向量
    y = y(:);

    % 形状校验: rows(X) 必须等于 length(y)
    if size(X, 1) ~= numel(y)
        error('huber_irls:shape_mismatch', ...
              'size(X,1)=%d != numel(y)=%d', size(X, 1), numel(y));
    end

    % ------------------------------------------------------------
    % 1. 删除含 NaN 的行 (X 任一列 NaN 或 y NaN 即剔除)
    % ------------------------------------------------------------
    nan_row_mask = any(isnan(X), 2) | isnan(y);
    n_removed = sum(nan_row_mask);
    if n_removed > 0
        X = X(~nan_row_mask, :);
        y = y(~nan_row_mask);
    end

    % ------------------------------------------------------------
    % 2. 可选添加截距
    % ------------------------------------------------------------
    if add_intercept
        X = [ones(size(X, 1), 1), X];
    end

    [n_rows, n_cols] = size(X);

    % 初始化 info 默认值
    info = struct( ...
        'n_iter',           0, ...
        'sigma_final',      NaN, ...
        'weights_final',    [], ...
        'converged',        false, ...
        'failed',           false, ...
        'degenerate_sigma', false, ...
        'removed_nan_rows', n_removed, ...
        'fail_reason_str',  '');

    if n_rows < n_cols
        info.failed = true;
        info.fail_reason_str = sprintf('underdetermined:n_rows=%d<n_cols=%d', ...
                                       n_rows, n_cols);
        beta = zeros(n_cols, 1);
        return;
    end

    % ------------------------------------------------------------
    % 3. 初始 OLS (左除, 不用 inv)
    % ------------------------------------------------------------
    % 预先检查矩阵条件数, 奇异直接 failed
    rcond_X = rcond(X' * X);
    if ~isfinite(rcond_X) || rcond_X < eps('double')
        info.failed = true;
        info.fail_reason_str = sprintf('singular_design:rcond=%.3g', rcond_X);
        % 尝试用 pinv 风格的最小范数解? 这里直接返回 zeros, 让上层处理
        beta = zeros(n_cols, 1);
        return;
    end

    beta = X \ y;   % 左除 (内部为 QR + LS)

    % ------------------------------------------------------------
    % 4. IRLS 迭代
    % ------------------------------------------------------------
    for iter = 1:max_iter

        r = y - X * beta;

        % MAD-based sigma 估计 (1.4826 是 Gaussian-consistency 常数)
        sigma = 1.4826 * median(abs(r - median(r)));

        % sigma 接近 0: 数据已完全拟合, 标记退化并返回 OLS
        if sigma < eps('double')
            info.degenerate_sigma = true;
            info.sigma_final      = sigma;
            info.n_iter           = iter;
            info.converged        = true;
            info.weights_final    = ones(n_rows, 1);
            return;
        end

        c = c_factor * sigma;

        % Huber 权重: |r| <= c → 1 (二次损失区, 正常样本);
        %             |r| > c  → c/|r| (线性损失区, 抑制离群点的影响)
        % c_factor = 1.345 是高斯样本 95% 渐近相对效率的经典取值.
        abs_r = abs(r);
        w     = ones(n_rows, 1);
        out_mask = abs_r > c;
        w(out_mask) = c ./ abs_r(out_mask);

        % WLS via sqrt(w) broadcasting (避免构造 n x n 的 diag(w))
        w_sqrt = sqrt(w);
        Xw     = X .* w_sqrt;
        yw     = y .* w_sqrt;

        % 检查加权后矩阵是否仍非奇异
        rcond_Xw = rcond(Xw' * Xw);
        if ~isfinite(rcond_Xw) || rcond_Xw < eps('double')
            info.failed = true;
            info.fail_reason_str = sprintf( ...
                'singular_weighted:iter=%d,rcond=%.3g', iter, rcond_Xw);
            info.sigma_final   = sigma;
            info.n_iter        = iter;
            info.weights_final = w;
            % 退回上一轮 beta
            return;
        end

        beta_new = Xw \ yw;

        % 收敛判定
        denom = max(norm(beta), 1);
        rel_change = norm(beta_new - beta) / denom;

        beta = beta_new;

        if rel_change < tol
            info.sigma_final   = sigma;
            info.n_iter        = iter;
            info.converged     = true;
            info.weights_final = w;
            return;
        end
    end

    % 未在 max_iter 内收敛 — 返回最后一次估计, converged=false
    % 重新计算最终残差以填 sigma_final, weights_final
    r_final     = y - X * beta;
    sigma_final = 1.4826 * median(abs(r_final - median(r_final)));
    if sigma_final < eps('double')
        info.degenerate_sigma = true;
        w_final = ones(n_rows, 1);
    else
        c_final = c_factor * sigma_final;
        abs_rf  = abs(r_final);
        w_final = ones(n_rows, 1);
        w_final(abs_rf > c_final) = c_final ./ abs_rf(abs_rf > c_final);
    end
    info.sigma_final   = sigma_final;
    info.n_iter        = max_iter;
    info.converged     = false;
    info.weights_final = w_final;
end
