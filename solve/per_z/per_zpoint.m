function zres = per_zpoint(frame_results, cfg)
% per_zpoint  把单 z 点的多帧拟合结果聚合为均值中心 + 不确定度
%
% 用法:
%   zres = per_zpoint(frame_results, cfg);
%
% 输入:
%   frame_results   struct array, 每帧来自 fit_A2_center, 必含字段:
%                     u_c_pix, v_c_pix,
%                     sigma_center_u_pix, sigma_center_v_pix,
%                     qc_pass, qc_reason,
%                     zone_id_str, feature_id, round_id, test_mode_str
%   cfg             struct, 来自 cfg_default
%
% 输出:
%   zres   struct, 含:
%     - 分组字段: zone_id_str, feature_id, round_id, test_mode_str
%     - 均值: u_mean_pix, v_mean_pix
%     - 四类 sigma (背景文档第 8 章):
%         sigma_*_mean_repeat_pix : 帧间散布 / sqrt(N_eff)
%         sigma_*_mean_fit_pix    : 单帧拟合 sigma 的 RMS / sqrt(N_eff)
%         sigma_*_mean_gate_pix   : max(repeat, fit), algorithm gate 用
%         sigma_*_mean_wls_pix    : 按 cfg.sigma_mean_combine_str 选择, 给 WLS
%     - 统计: N_kept, N_eff_u, N_eff_v, n_dropped_qc, n_dropped_3sigma
%     - algorithm gate 标志: algorithm_gate_warning_u/v
%     - qc_pass, qc_reason
%
% 算法步骤:
%   (1) 拷贝分组字段
%   (2) 删除 qc_pass=false 帧 (n_dropped_qc)
%   (3) NaN 删除
%   (4) 3-sigma trim (基于 MAD), u/v 各自 mask 取交集
%   (5) 均值
%   (6) lag-1 autocorr 估 N_eff
%   (7) 输出四类 sigma
%   (8) algorithm gate warning
%
% v0.1.1 要点:
%   - sigma_floor 不在此应用, 留给 WLS 阶段
%   - algorithm gate 是 warning 不是 hard QC, 不删 z 点
%   - sigma_u_mean_gate / wls 分开计算, 不混用

% ---------- (1) 拷贝分组字段 ----------
if isempty(frame_results)
    error('per_zpoint:empty_input', 'frame_results is empty');
end

zres = struct();
zres.zone_id_str    = frame_results(1).zone_id_str;
zres.feature_id     = frame_results(1).feature_id;
zres.round_id       = frame_results(1).round_id;
zres.test_mode_str  = frame_results(1).test_mode_str;

% ---------- (2) 删除 qc_pass=false ----------
qc_ok = false(numel(frame_results), 1);
for i = 1:numel(frame_results)
    qc_ok(i) = logical(frame_results(i).qc_pass);
end
n_dropped_qc = sum(~qc_ok);
fr_ok = frame_results(qc_ok);

if numel(fr_ok) < cfg.N_frame_min
    zres = fill_zres_defaults(zres);
    zres.N_kept = 0;
    zres.n_dropped_qc = n_dropped_qc;
    zres.n_dropped_3sigma = 0;
    zres.qc_pass = false;
    zres.qc_reason = sprintf('too_few_frames_qc:%d', numel(fr_ok));
    zres.algorithm_qc_pass   = false;
    zres.algorithm_qc_reason = zres.qc_reason;
    return;
end

% 提取数值列 (含 Task 1: truth 列, 缺字段时 isfield 兜底)
u_pix       = zeros(numel(fr_ok), 1);
v_pix       = zeros(numel(fr_ok), 1);
sigma_u_pix = zeros(numel(fr_ok), 1);
sigma_v_pix = zeros(numel(fr_ok), 1);
u_true_pix_frames = NaN(numel(fr_ok), 1);   % Task 1: 每帧 truth
v_true_pix_frames = NaN(numel(fr_ok), 1);
has_truth_frames  = false(numel(fr_ok), 1);
for i = 1:numel(fr_ok)
    u_pix(i)       = fr_ok(i).u_c_pix;
    v_pix(i)       = fr_ok(i).v_c_pix;
    sigma_u_pix(i) = fr_ok(i).sigma_center_u_pix;
    sigma_v_pix(i) = fr_ok(i).sigma_center_v_pix;
    % Task 1: 仅当 frame_result 经过 attach_truth_snapshot 才有这些字段;
    % 手工构造的 frame_result (例如 test_per_zpoint.make_one_frame) 不会有,
    % 此时 has_truth=false, truth 列为 NaN, 不报错.
    if isfield(fr_ok(i), 'has_truth') && fr_ok(i).has_truth
        has_truth_frames(i)  = true;
        if isfield(fr_ok(i), 'u_true_pix')
            u_true_pix_frames(i) = fr_ok(i).u_true_pix;
        end
        if isfield(fr_ok(i), 'v_true_pix')
            v_true_pix_frames(i) = fr_ok(i).v_true_pix;
        end
    end
end

% ---------- (3) NaN 删除 ----------
nan_mask = isnan(u_pix) | isnan(v_pix) | isnan(sigma_u_pix) | isnan(sigma_v_pix);
u_pix(nan_mask)       = [];
v_pix(nan_mask)       = [];
sigma_u_pix(nan_mask) = [];
sigma_v_pix(nan_mask) = [];
% truth 列对齐删除 (与 u_pix 同步, 保证后续 3σ keep 索引能正确切 truth)
u_true_pix_frames(nan_mask) = [];
v_true_pix_frames(nan_mask) = [];
has_truth_frames(nan_mask)  = [];

if numel(u_pix) < cfg.N_frame_min
    zres = fill_zres_defaults(zres);
    zres.N_kept = 0;
    zres.n_dropped_qc = n_dropped_qc;
    zres.n_dropped_3sigma = 0;
    zres.qc_pass = false;
    zres.qc_reason = sprintf('too_few_frames_nan:%d', numel(u_pix));
    zres.algorithm_qc_pass   = false;
    zres.algorithm_qc_reason = zres.qc_reason;
    return;
end

% ---------- (4) 3-sigma trim ----------
[~, keep_u] = three_sigma_trim(u_pix, cfg.three_sigma_trim_factor);
[~, keep_v] = three_sigma_trim(v_pix, cfg.three_sigma_trim_factor);
keep = keep_u & keep_v;

u_kept       = u_pix(keep);
v_kept       = v_pix(keep);
sigma_u_kept = sigma_u_pix(keep);
sigma_v_kept = sigma_v_pix(keep);
% Task 1: truth 列同步保留
u_true_kept       = u_true_pix_frames(keep);
v_true_kept       = v_true_pix_frames(keep);
has_truth_kept    = has_truth_frames(keep);

n_dropped_3sigma = sum(~keep);
N_kept = sum(keep);

if N_kept < cfg.N_frame_min
    zres = fill_zres_defaults(zres);
    zres.N_kept = N_kept;
    zres.n_dropped_qc = n_dropped_qc;
    zres.n_dropped_3sigma = n_dropped_3sigma;
    zres.qc_pass = false;
    zres.qc_reason = sprintf('too_few_frames_after_trim:%d', N_kept);
    zres.algorithm_qc_pass   = false;
    zres.algorithm_qc_reason = zres.qc_reason;
    return;
end

% ---------- (5) 均值 ----------
zres.u_mean_pix = mean(u_kept);
zres.v_mean_pix = mean(v_kept);

% ---------- (6) N_eff (lag-1 autocorr) ----------
N_eff_u = estimate_N_eff(u_kept, cfg.autocorr_min_N, cfg.autocorr_rho_gate);
N_eff_v = estimate_N_eff(v_kept, cfg.autocorr_min_N, cfg.autocorr_rho_gate);

% ---------- (7) 四类 sigma ----------
% 帧间散布 sigma_repeat
zres.sigma_u_mean_repeat_pix = std(u_kept) / sqrt(N_eff_u);
zres.sigma_v_mean_repeat_pix = std(v_kept) / sqrt(N_eff_v);

% 单帧拟合 sigma 的均值 sigma_fit
zres.sigma_u_mean_fit_pix = sqrt(mean(sigma_u_kept.^2)) / sqrt(N_eff_u);
zres.sigma_v_mean_fit_pix = sqrt(mean(sigma_v_kept.^2)) / sqrt(N_eff_v);

% algorithm gate 用: max
zres.sigma_u_mean_gate_pix = max(zres.sigma_u_mean_repeat_pix, ...
                                  zres.sigma_u_mean_fit_pix);
zres.sigma_v_mean_gate_pix = max(zres.sigma_v_mean_repeat_pix, ...
                                  zres.sigma_v_mean_fit_pix);

% WLS 用: 按 cfg.sigma_mean_combine_str
switch cfg.sigma_mean_combine_str
    case 'max'
        zres.sigma_u_mean_wls_pix = zres.sigma_u_mean_gate_pix;
        zres.sigma_v_mean_wls_pix = zres.sigma_v_mean_gate_pix;
    case 'rss'
        zres.sigma_u_mean_wls_pix = sqrt(zres.sigma_u_mean_repeat_pix^2 + ...
                                         zres.sigma_u_mean_fit_pix^2);
        zres.sigma_v_mean_wls_pix = sqrt(zres.sigma_v_mean_repeat_pix^2 + ...
                                         zres.sigma_v_mean_fit_pix^2);
    case 'repeat_only'
        zres.sigma_u_mean_wls_pix = zres.sigma_u_mean_repeat_pix;
        zres.sigma_v_mean_wls_pix = zres.sigma_v_mean_repeat_pix;
    case 'fit_only'
        zres.sigma_u_mean_wls_pix = zres.sigma_u_mean_fit_pix;
        zres.sigma_v_mean_wls_pix = zres.sigma_v_mean_fit_pix;
    otherwise
        error('per_zpoint:bad_sigma_mode', ...
            'cfg.sigma_mean_combine_str=%s not recognized', ...
            cfg.sigma_mean_combine_str);
end

% ---------- (8) algorithm gate warning (不删 z 点) ----------
zres.algorithm_gate_warning_u = ...
    zres.sigma_u_mean_gate_pix > cfg.sigma_center_mean_gate_pix;
zres.algorithm_gate_warning_v = ...
    zres.sigma_v_mean_gate_pix > cfg.sigma_center_mean_gate_pix;

% ---------- (9) Task 1: truth 聚合 (kept 帧的真值均值) ----------
% 仅当 *所有* kept 帧都有 has_truth=true 才认定本 z 有 truth.
% 仿真模式下 N_frame 帧共享同一 (u_true, v_true), std 理论为 0;
% std 大于 cfg.truth_consistency_tol_pix 视为异常, 给 warning 但不 fail.
if ~isempty(has_truth_kept) && all(has_truth_kept) ...
        && all(isfinite(u_true_kept)) && all(isfinite(v_true_kept))
    zres.has_truth   = true;
    zres.u_true_pix  = mean(u_true_kept);
    zres.v_true_pix  = mean(v_true_kept);
    if N_kept >= 2
        zres.u_true_std_pix = std(u_true_kept);
        zres.v_true_std_pix = std(v_true_kept);
    else
        zres.u_true_std_pix = 0;
        zres.v_true_std_pix = 0;
    end
    zres.truth_consistency_warning = ...
        zres.u_true_std_pix > cfg.truth_consistency_tol_pix ...
        || zres.v_true_std_pix > cfg.truth_consistency_tol_pix;
    zres.err_u_mean_pix = zres.u_mean_pix - zres.u_true_pix;
    zres.err_v_mean_pix = zres.v_mean_pix - zres.v_true_pix;
    zres.err_r_mean_pix = hypot(zres.err_u_mean_pix, zres.err_v_mean_pix);
else
    zres.has_truth                 = false;
    zres.u_true_pix                = NaN;
    zres.v_true_pix                = NaN;
    zres.u_true_std_pix            = NaN;
    zres.v_true_std_pix            = NaN;
    zres.truth_consistency_warning = false;
    zres.err_u_mean_pix            = NaN;
    zres.err_v_mean_pix            = NaN;
    zres.err_r_mean_pix            = NaN;
end

% ---------- (10) Task 1: sigma 分量字段 alias (Task 5/6 升级为真实值) ----------
% model / mc_floor 等暂未估计, 填 NaN (不填 0 避免误导). gate/wls 维持原逻辑.
zres.sigma_u_mean_model_pix    = NaN;
zres.sigma_v_mean_model_pix    = NaN;
zres.sigma_u_mean_mc_floor_pix = NaN;
zres.sigma_v_mean_mc_floor_pix = NaN;

% ---------- (11) Task 1: algorithm_qc 别名 ----------
% 与单帧的处理一致: legacy_alias, 后续 Task 5/6 升级语义
zres.algorithm_qc_pass   = true;       % 与下方 qc_pass=true 同步
zres.algorithm_qc_reason = 'ok';
zres.algorithm_qc_stage  = 'legacy_alias';

% ---------- 统计 ----------
zres.N_kept           = N_kept;
zres.N_eff_u          = N_eff_u;
zres.N_eff_v          = N_eff_v;
zres.n_dropped_qc     = n_dropped_qc;
zres.n_dropped_3sigma = n_dropped_3sigma;
zres.qc_pass          = true;
zres.qc_reason        = 'ok';

end


% =========================================
%  辅助函数
% =========================================
function zres = fill_zres_defaults(zres)
% 给 qc fail 的 zres 填默认 NaN 值, 保证字段完整 (含 Task 1 新增字段,
% 防止 struct array concat 时不同 z 字段集不一致)
zres.u_mean_pix              = NaN;
zres.v_mean_pix              = NaN;
zres.sigma_u_mean_repeat_pix = NaN;
zres.sigma_v_mean_repeat_pix = NaN;
zres.sigma_u_mean_fit_pix    = NaN;
zres.sigma_v_mean_fit_pix    = NaN;
zres.sigma_u_mean_gate_pix   = NaN;
zres.sigma_v_mean_gate_pix   = NaN;
zres.sigma_u_mean_wls_pix    = NaN;
zres.sigma_v_mean_wls_pix    = NaN;
zres.algorithm_gate_warning_u = false;
zres.algorithm_gate_warning_v = false;
zres.N_eff_u = 0;
zres.N_eff_v = 0;

% Task 1: truth / alias 字段 (qc_fail 路径也必须填齐, 保证 struct array 一致)
zres.has_truth                 = false;
zres.u_true_pix                = NaN;
zres.v_true_pix                = NaN;
zres.u_true_std_pix            = NaN;
zres.v_true_std_pix            = NaN;
zres.truth_consistency_warning = false;
zres.err_u_mean_pix            = NaN;
zres.err_v_mean_pix            = NaN;
zres.err_r_mean_pix            = NaN;
zres.sigma_u_mean_model_pix    = NaN;
zres.sigma_v_mean_model_pix    = NaN;
zres.sigma_u_mean_mc_floor_pix = NaN;
zres.sigma_v_mean_mc_floor_pix = NaN;
zres.algorithm_qc_pass         = false;     % qc fail 路径
zres.algorithm_qc_reason       = '';        % 调用方覆盖
zres.algorithm_qc_stage        = 'legacy_alias';
end


function [x_kept, keep_mask] = three_sigma_trim(x, factor)
% 基于 MAD 的稳健 3σ 剔除
%
% sigma ≈ 1.4826 × median(|x - median(x)|)
% keep: |x - med| <= factor × sigma_mad
%
% 当 MAD ≈ 0 (数据完全一致或近似) 时全部保留, 避免误删.

med = median(x);
mad_sigma = 1.4826 * median(abs(x - med));
if mad_sigma < eps
    keep_mask = true(size(x));
else
    keep_mask = abs(x - med) <= factor * mad_sigma;
end
x_kept = x(keep_mask);
end


function N_eff = estimate_N_eff(x, N_min, rho_gate)
% 基于 lag-1 自相关估有效样本数
%
% rho1 = sum(x_c(1:N-1) .* x_c(2:N)) / sum(x_c^2),  x_c = x - mean(x)
% |rho1| < gate → N_eff = N
% 否则 N_eff = N * (1 - |rho1|) / (1 + |rho1|)
%
% 物理意义: 若相邻帧不独立 (例如温漂/机械漂移), 直接用 N 会低估 σ_mean.
% AR(1) 假设下, 自相关 ρ 越大, 有效样本数越少; 公式 (1-ρ)/(1+ρ) 是
% 单参数 AR(1) 的渐近 N_eff/N 近似. 下限 1 避免 N_eff → 0 导致除零.

N = numel(x);
if N < N_min
    N_eff = N;
    return;
end
x_c = x - mean(x);
denom = sum(x_c.^2);
if denom < eps
    N_eff = N;
    return;
end
rho1 = sum(x_c(1:end-1) .* x_c(2:end)) / denom;
if abs(rho1) < rho_gate
    N_eff = N;
else
    N_eff = max(1, N * (1 - abs(rho1)) / (1 + abs(rho1)));
end
end
