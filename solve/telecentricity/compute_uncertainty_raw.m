function U = compute_uncertainty_raw(fres, cfg, u_rep_x_mrad, u_rep_y_mrad)
% compute_uncertainty_raw  v0.1 简化不确定度合成 (3 项, mrad^2)
%
% 用法:
%   U = compute_uncertainty_raw(fres, cfg);                      % 单 round
%   U = compute_uncertainty_raw(fres, cfg, urep_x, urep_y);      % 多 round
%
% 输入:
%   fres            来自 per_feature_round 的 struct
%   cfg             来自 cfg_default
%   u_rep_x_mrad    (可选, 默认 0) 多轮 θ_x 散布的 std (mrad)
%   u_rep_y_mrad    (可选, 默认 0) 多轮 θ_y 散布的 std (mrad)
%
% 输出 U struct, 含:
%   test_mode_str
%   u2_kx_term_mrad2, u2_ky_term_mrad2          % WLS 斜率项贡献
%   u2_stage_x_mrad2, u2_stage_y_mrad2          % stage 残差贡献 (来自 cfg)
%   u2_rep_x_mrad2,   u2_rep_y_mrad2            % 重复性贡献 (外部传入)
%   u2_theta_x_raw_mrad2, u2_theta_y_raw_mrad2  % 单分量合成
%   u2_theta_raw_mrad2                          % 矢量灵敏度合成
%   U_raw_k2_mrad                               % k=2 扩展不确定度
%   budget_table                                % 贡献分项表
%
% 关键:
%   - 灵敏度 sens = p/M (object) 或 p (image), 可能为负, u² 用 sens²
%   - stage_x/y 残差来自 cfg.u_stage_residual_*_mrad, 不是 truth
%   - theta_raw 接近 0 (< cfg.theta_zero_floor_mrad) 时用保守合成
%     u² = u²(θ_x) + u²(θ_y) (退化为分量相加)

if nargin < 3 || isempty(u_rep_x_mrad)
    u_rep_x_mrad = 0;
end
if nargin < 4 || isempty(u_rep_y_mrad)
    u_rep_y_mrad = 0;
end

U = struct();
U.test_mode_str = fres.test_mode_str;

% ---- 灵敏度 ----
switch fres.test_mode_str
    case 'object'
        sens = cfg.p_um_per_pix / cfg.M_dimless;
    case 'image'
        sens = cfg.p_um_per_pix;
    otherwise
        error('compute_uncertainty_raw:bad_mode', ...
            'test_mode_str=%s', fres.test_mode_str);
end
% 注: sens 可能为负 (object-side M=-1), 但 u^2 = sens^2 * u_k^2 仍正确

% ---- k 拟合项 ----
U.u2_kx_term_mrad2 = sens^2 * fres.u_kx_pix_per_mm^2;
U.u2_ky_term_mrad2 = sens^2 * fres.u_ky_pix_per_mm^2;

% ---- stage runout 残差 (从 cfg) ----
U.u2_stage_x_mrad2 = cfg.u_stage_residual_x_mrad^2;
U.u2_stage_y_mrad2 = cfg.u_stage_residual_y_mrad^2;

% ---- 重复性 (外部传入) ----
U.u2_rep_x_mrad2 = u_rep_x_mrad^2;
U.u2_rep_y_mrad2 = u_rep_y_mrad^2;

% ---- 单分量合成 ----
U.u2_theta_x_raw_mrad2 = U.u2_kx_term_mrad2 + U.u2_stage_x_mrad2 + U.u2_rep_x_mrad2;
U.u2_theta_y_raw_mrad2 = U.u2_ky_term_mrad2 + U.u2_stage_y_mrad2 + U.u2_rep_y_mrad2;

% ---- 矢量灵敏度合成 ----
% θ = sqrt(θ_x² + θ_y²)
% ∂θ/∂θ_x = θ_x / θ, ∂θ/∂θ_y = θ_y / θ
% u²(θ) = (θ_x/θ)² u²(θ_x) + (θ_y/θ)² u²(θ_y)
%
% θ 接近 0 时退化, 用保守合成: u²(θ) = u²(θ_x) + u²(θ_y)
theta_raw = fres.theta_raw_mrad;
if theta_raw > cfg.theta_zero_floor_mrad
    fx = fres.theta_x_raw_mrad / theta_raw;
    fy = fres.theta_y_raw_mrad / theta_raw;
    U.u2_theta_raw_mrad2 = fx^2 * U.u2_theta_x_raw_mrad2 + ...
                           fy^2 * U.u2_theta_y_raw_mrad2;
else
    U.u2_theta_raw_mrad2 = U.u2_theta_x_raw_mrad2 + U.u2_theta_y_raw_mrad2;
end

% ---- k=2 扩展不确定度 ----
% k=2 对应正态分布约 95% 包含概率, 行业惯例的报告口径;
% 与 cfg.U_raw_target_k2_mrad、cfg.theta_spec_mrad 一致, 便于直接判通否.
U.U_raw_k2_mrad = 2 * sqrt(U.u2_theta_raw_mrad2);

% ---- 预算 table ----
U.budget_table = build_budget_table(U);

end


% =========================================
function T = build_budget_table(U)
% 构造贡献分项表 (term, contrib_mrad, pct)
% pct 基于各 u² 在 u2_theta_raw 中的比例 (近似, 矢量合成精度有限)

names = {'k_x_fit'; 'k_y_fit'; ...
         'stage_x_residual'; 'stage_y_residual'; ...
         'rep_x'; 'rep_y'};
contrib_u2 = [U.u2_kx_term_mrad2; U.u2_ky_term_mrad2; ...
              U.u2_stage_x_mrad2; U.u2_stage_y_mrad2; ...
              U.u2_rep_x_mrad2; U.u2_rep_y_mrad2];
contrib_mrad = sqrt(contrib_u2);

% pct: 各分项 (单分量 u²) 在 单分量合成 u_theta_x + u_theta_y 中的占比 (近似)
% 用 u2_theta_x_raw + u2_theta_y_raw 作分母, 而非矢量合成后的
total_u2 = U.u2_theta_x_raw_mrad2 + U.u2_theta_y_raw_mrad2;
if total_u2 > eps
    pct = 100 * contrib_u2 / total_u2;
else
    pct = zeros(size(contrib_u2));
end

% MATLAB: table; Octave (无 table): 等价 struct-of-columns 回退
% (budget_table 仅诊断/报告用, 不进入 U 或判定数学 → 回退不影响交付物结果)
if exist('table', 'builtin') == 5 || exist('table', 'file') == 2
    T = table(names, contrib_mrad, pct, ...
        'VariableNames', {'term', 'contrib_mrad', 'pct'});
else
    T = struct('term', {names}, 'contrib_mrad', contrib_mrad, 'pct', pct);
end
end
