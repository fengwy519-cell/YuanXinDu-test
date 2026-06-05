function [alpha, info] = solve_linear_nuisance_qr(A, b, opts)
% solve_linear_nuisance_qr  (Task 3) variable-projection 内层线性求解 (QR)
%
% 用法:
%   alpha = solve_linear_nuisance_qr(A, b);
%   [alpha, info] = solve_linear_nuisance_qr(A, b, struct('rcond_warn', 1e-12));
%
% 输入:
%   A     [n × p] 设计矩阵 (n >> p), 在 template centroid fit 里通常是
%         [1, Δu, Δv, -T]  (p = 4)
%   b     [n × 1] 观测向量 (例如 I_DN)
%   opts  (可选) struct:
%           .rcond_warn   秩亏告警阈值 (默认 1e-12)
%
% 输出:
%   alpha   [p × 1] 最小二乘解  A * alpha ≈ b
%   info    struct:
%             .rank_R         R 对角线非零元数 (基于 cond)
%             .rcond_R        triu R 的简易条件数估计 (min/max diag)
%             .residual_norm  ||A * alpha - b||
%             .qr_used        true (始终走 QR, 永不调 inv)
%
% 设计:
%   走 QR. 项目硬性规则禁 inv(). 用 economy-size QR + backslash:
%       [Q, R] = qr(A, 0);     %  A = Q * R, R 上三角 (p × p)
%       alpha  = R \ (Q' * b); % MATLAB 自动用 R 的上三角性质
%
%   秩亏 / 病态时 alpha 退化, 这里给 info, 由上层决定如何处理.
%   不在本函数 fall back, 不抛错: 让上层有完整诊断空间.

if nargin < 3 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'rcond_warn'), opts.rcond_warn = 1e-12; end

[n, p] = size(A);
assert(isvector(b) && numel(b) == n, ...
    'solve_linear_nuisance_qr: size(A,1) must equal numel(b)');
b = b(:);

[Q, R] = qr(A, 0);     % economy-size

diagR_abs = abs(diag(R));
maxR = max(diagR_abs);
if maxR <= 0
    minR = 0; rcond_R = 0;
else
    minR = min(diagR_abs);
    rcond_R = minR / maxR;
end

% R \ (Q'*b) 用 backslash, MATLAB 检测 R 为上三角后走 back-substitution.
% 禁 inv() — 这里完全没有 inv 调用.
% 秩亏(大|z|模糊 → 模板列与 ramp 近共线)时 R 近奇异, backslash 会刷
% "矩阵在工作精度内为奇异" 警告 —— 数值由上层处理(LM 拒步 / 协方差 low_obs
% gate 排除),且 rcond_R/rank_R 仍如实给上层诊断;故**就地静默该警告**避免
% 优化器多次迭代时刷屏(尤其手写 LM 的 FD Jacobian 反复求值)。
rhs = Q' * b;
prev_warn = warning();
warning('off', 'MATLAB:nearlySingularMatrix');
warning('off', 'MATLAB:singularMatrix');
warning('off', 'Octave:nearly-singular-matrix');
warning('off', 'Octave:singular-matrix');
alpha = R \ rhs;
warning(prev_warn);

% Residual
resid = A * alpha - b;

info = struct( ...
    'rank_R',         sum(diagR_abs > opts.rcond_warn * maxR), ...
    'rcond_R',        rcond_R, ...
    'residual_norm',  norm(resid), ...
    'qr_used',        true);

end
