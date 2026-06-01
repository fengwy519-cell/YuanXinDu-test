function m = precision_metrics_from_zres(all_zres)
% precision_metrics_from_zres  从 per-z zres 数组提取分层精度的前两层 (vs z)。
%
% 三层精度(用户要求)中,L1 单帧 / L2 单Z 都能纯由 zres 派生(不重跑):
%   L1 单帧质心精度 (px):
%       sigma_frame      ≈ σ_repeat · √N_eff   —— 经验单帧定心抖动 (跨帧 std)
%       sigma_fit_frame  ≈ σ_fit_mean · √N_eff —— 协方差派生的单帧 σ
%       (两者比值 ≈1 → σ_fit 诚实; ≫1 → σ_fit 过自信; ≪1 → 保守)
%   L2 单 Z 均值精度 (px):
%       sigma_zmean      = σ_mean_wls          —— 当前 N_frame 平均后该 z 点中心精度
%   (L3 远心度精度 σ_θ / U 由 per_feature_round + compute_uncertainty_raw 给,
%    见 run_precision_scan; 不在本函数。)
%
% 输入: all_zres  per_zpoint 输出的 struct array (需含 z_actual_mm)
% 输出 m: 只保留 qc_pass 的 z 点, 各字段为列向量 (按输入顺序):
%   .z_mm
%   .sigma_frame_u_px / .sigma_frame_v_px           (L1 经验)
%   .sigma_fit_frame_u_px / .sigma_fit_frame_v_px   (L1 协方差)
%   .sigma_zmean_u_px / .sigma_zmean_v_px           (L2)
%   .N_eff_u / .N_eff_v / .N_kept

z = []; sfu=[]; sfv=[]; sffu=[]; sffv=[]; szu=[]; szv=[]; neu=[]; nev=[]; nk=[];
for i = 1:numel(all_zres)
    zr = all_zres(i);
    if ~(isfield(zr, 'qc_pass') && zr.qc_pass), continue; end
    neu_i = max(1, getf(zr, 'N_eff_u', 1));
    nev_i = max(1, getf(zr, 'N_eff_v', 1));
    z(end+1,1)    = getf(zr, 'z_actual_mm', NaN);              %#ok<AGROW>
    % L1: 单帧 σ = 均值 σ × √N_eff (逆 √N 还原)
    sfu(end+1,1)  = getf(zr, 'sigma_u_mean_repeat_pix', NaN) * sqrt(neu_i); %#ok<AGROW>
    sfv(end+1,1)  = getf(zr, 'sigma_v_mean_repeat_pix', NaN) * sqrt(nev_i); %#ok<AGROW>
    sffu(end+1,1) = getf(zr, 'sigma_u_mean_fit_pix', NaN) * sqrt(neu_i);    %#ok<AGROW>
    sffv(end+1,1) = getf(zr, 'sigma_v_mean_fit_pix', NaN) * sqrt(nev_i);    %#ok<AGROW>
    % L2: z-均值 σ
    szu(end+1,1)  = getf(zr, 'sigma_u_mean_wls_pix', NaN);     %#ok<AGROW>
    szv(end+1,1)  = getf(zr, 'sigma_v_mean_wls_pix', NaN);     %#ok<AGROW>
    neu(end+1,1)  = neu_i;  nev(end+1,1) = nev_i;              %#ok<AGROW>
    nk(end+1,1)   = getf(zr, 'N_kept', NaN);                   %#ok<AGROW>
end

m = struct('z_mm', z, ...
    'sigma_frame_u_px', sfu, 'sigma_frame_v_px', sfv, ...
    'sigma_fit_frame_u_px', sffu, 'sigma_fit_frame_v_px', sffv, ...
    'sigma_zmean_u_px', szu, 'sigma_zmean_v_px', szv, ...
    'N_eff_u', neu, 'N_eff_v', nev, 'N_kept', nk);
end


function v = getf(s, f, default)
if isfield(s, f) && ~isempty(s.(f)), v = s.(f); else, v = default; end
end
