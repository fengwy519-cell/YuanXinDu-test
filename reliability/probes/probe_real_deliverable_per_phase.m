function out = probe_real_deliverable_per_phase(records_path)
% probe_real_deliverable_per_phase  (§6 最终背书) 把已存 MC records 过【真实交付物链路】
% per_zpoint → per_feature_round (每 ray=每相位), 核交付物报告的 U(θ) 是否诚实。
%
% 用法 (MATLAB/Octave 项目根目录):
%   probe_real_deliverable_per_phase('output/mc_nominal/records_<时间戳>.mat')
%
% 动机: task5 的 umu-加权 κ_θ=5-21 已查明是相位相关 EVEN-in-z bias 的估计器假象(E13)。
% 但那是 MC 内部【重实现】的斜率/SE。本脚本改用【交付物自己的】per_zpoint(max(σrep,σfit)
% 加权) + per_feature_round(WLS + √chi2_red 外缩放) 得每相位的 (θ̂, U_kx), 再跨相位核:
%   κ_θ_real = std_rays(θ̂) / mean_rays(U_kx_centroid)
%     ≈1 ⟹ 交付物报告的 U(θ) 与真实跨相位散布一致 → U(θ) 诚实(算法+报告双背书);
%     >1 ⟹ 交付物仍低估 → 需把 per_feature_round WLS 改对称权重 / 补 σ_model。
% 关键: 交付物的 √chi2_red 外缩放——偶 bias 进线性拟合残差 → chi2_red>1 → U 自动放大,
%       很可能已让 U 诚实。本脚本就是验证这一点。
%
% 不重新拟合: MC record 的单帧 fit (u_fit/sigma_fit) 直接喂 per_zpoint, 秒级。
%
% 输出 out: struct array (pattern×axis), 含 std_theta / mean_U / bias / κ_θ_real / mean_chi2。

% ---- 路径 ----
this = mfilename('fullpath');
if isempty(this), root = pwd; else, root = fileparts(fileparts(this)); end addpath(genpath(fullfile(root, 'solve'))); addpath(genpath(fullfile(root, 'simulate'))); addpath(genpath(fullfile(root, 'reliability')));

assert(ischar(records_path) || (isstring(records_path) && isscalar(records_path)), ...
    'probe_real_deliverable_per_phase:bad_path', 'records_path 须 char/string');
records_path = char(records_path);
assert(exist(records_path, 'file') == 2, ...
    'probe_real_deliverable_per_phase:no_file', 'records 文件不存在: %s', records_path);

S = load(records_path, 'records');
recs = S.records;
cfg = cfg_default();
mode = 'image';   % sens = p_um_per_pix (=2.5), 与探针 sens 一致; κ_θ_real 与 mode 无关(sens 抵消)
pats = unique({recs.pattern});

% 静音 per_feature_round 的 large_chi2 告警: 本探针故意在高 chi2(偶 bias)区跑上百 fit,
% 告警会刷屏。仅在本探针内关闭, 生产管线里该告警仍有效(提示线性拟合差)。save/restore 无副作用。
ws = warning('off', 'wls_qr_fit:large_chi2');
restore_w = onCleanup(@() warning(ws));

fprintf('\n================================================================\n');
fprintf('  §6 真实交付物 per-phase: κ_θ_real = std(θ̂) / mean(交付物 U_kx)\n');
fprintf('================================================================\n');
fprintf('  records: %s  (%d recs)\n', records_path, numel(recs));
fprintf('  每 ray(相位) 过 per_zpoint→per_feature_round 得 (θ̂, U_kx); 跨 ray 统计.\n');
fprintf('  κθ_real≈1 ⟹ 交付物 U(θ) 诚实; >1 ⟹ 仍低估 (需改 WLS 权重/补 σ_model).\n\n');
fprintf('%-4s %2s %5s %5s | %10s %10s %10s | %7s %7s | %8s\n', ...
    'pat','ax','nOK','nFail','std_theta','mean_U','bias','U/std','chi2','κθ_real');
fprintf('-------------------------------------------------------------------------------------------\n');

out = struct('pattern',{},'axis',{},'n_ok',{},'std_theta_mrad',{},'mean_U_mrad',{}, ...
    'bias_mrad',{},'kappa_theta_real',{},'mean_chi2_red',{},'n_fail',{});

for ip = 1:numel(pats)
    pat = pats{ip};
    rr  = recs(strcmp({recs.pattern}, pat));
    rays = unique(double([rr.ray_idx]));  rays = rays(rays > 0);
    TX=[]; TY=[]; UX=[]; UY=[]; C2u=[]; C2v=[]; nfail = 0;
    for r = rays(:).'
        rs = rr(double([rr.ray_idx]) == r);
        uz = unique([rs.z_mm]);
        zres_arr = [];
        for iz = 1:numel(uz)
            g  = rs([rs.z_mm] == uz(iz));
            fr = build_frames(g, mode);
            zr = per_zpoint(fr, cfg);
            zr.z_actual_mm  = uz(iz);
            zr.z_nominal_mm = uz(iz);
            if isempty(zres_arr), zres_arr = zr; else, zres_arr(end+1) = zr; end %#ok<AGROW>
        end
        fres = per_feature_round(zres_arr, mode, cfg);
        if ~fres.qc_pass, nfail = nfail + 1; continue; end
        TX(end+1)=fres.theta_x_raw_mrad;       TY(end+1)=fres.theta_y_raw_mrad; %#ok<AGROW>
        UX(end+1)=fres.U_theta_x_centroid_mrad; UY(end+1)=fres.U_theta_y_centroid_mrad; %#ok<AGROW>
        C2u(end+1)=fres.chi2_red_u;            C2v(end+1)=fres.chi2_red_v; %#ok<AGROW>
    end
    for ax = {'u','v'}
        a = ax{1};
        if strcmp(a,'u'), T=TX; U=UX; C=C2u; else, T=TY; U=UY; C=C2v; end
        if numel(T) < 2, continue; end
        st = std(T); mu = mean(U); bi = mean(T); kr = st / max(eps, mu);
        fprintf('%-4s %2s %5d %5d | %10.4f %10.4f %+10.4f | %7.2f %7.2f | %8.2f\n', ...
            pat, a, numel(T), nfail, st, mu, bi, mu/max(eps,st), mean(C), kr);
        out(end+1) = struct('pattern',pat,'axis',a,'n_ok',numel(T), ...
            'std_theta_mrad',st,'mean_U_mrad',mu,'bias_mrad',bi, ...
            'kappa_theta_real',kr,'mean_chi2_red',mean(C),'n_fail',nfail); %#ok<AGROW>
    end
end

fprintf('\n解读:\n');
fprintf('  std_theta = 跨相位 θ̂ 实测散布(交付物 max(σrep,σfit) 加权 WLS).\n');
fprintf('  mean_U    = 交付物报告的 U_kx (k=1, 已含 √max(1,chi2_red) 外缩放).\n');
fprintf('  κθ_real   = std_theta/mean_U: ≈1 ⟹ 交付物 U(θ) 诚实; >1 ⟹ 仍低估.\n');
fprintf('  chi2      = 平均 chi2_red: >1 表明偶 bias 进了残差、U 已被 √chi2 放大(自洽机制).\n');
fprintf('  对比基准: task5 umu-κθ=5-21(旁路量假象); 探针 OLS ualg≈0.007-0.02(对称权重真散布).\n');
fprintf('  std_theta 落点揭示交付物 max(σrep,σfit) 权重对偶 bias 的敏感度.\n');
fprintf('================================================================\n\n');

outdir = fullfile(root, 'output', 'probe');
if exist(outdir, 'dir') ~= 7, mkdir(outdir); end
ts = datestr(now, 'yyyymmddTHHMMSS');
try, save(fullfile(outdir, sprintf('probe_real_deliverable_%s.mat', ts)), 'out'); catch, end

end


% =========================================================================
function fr = build_frames(g, mode)
% MC records(单 (ray,z) 的多帧) → per_zpoint 所需 frame_result schema.
% 关键: sigma_center ← sigma_fit (raw Hessian σ, 与真实管线一致; 非 κ-inflated sigma_used).
n = numel(g);
tmpl = struct('u_c_pix',NaN,'v_c_pix',NaN, ...
    'sigma_center_u_pix',NaN,'sigma_center_v_pix',NaN, ...
    'qc_pass',false,'qc_reason','ok', ...
    'zone_id_str','','feature_id','','round_id',1,'test_mode_str',mode, ...
    'has_truth',false,'u_true_pix',NaN,'v_true_pix',NaN);
fr = repmat(tmpl, n, 1);
for i = 1:n
    fr(i).u_c_pix             = g(i).u_fit_pix;
    fr(i).v_c_pix             = g(i).v_fit_pix;
    fr(i).sigma_center_u_pix  = g(i).sigma_fit_u_pix;
    fr(i).sigma_center_v_pix  = g(i).sigma_fit_v_pix;
    fr(i).qc_pass             = logical(g(i).success);
    fr(i).zone_id_str         = g(i).pattern;
    fr(i).feature_id          = g(i).pattern;
    fr(i).has_truth           = true;
    fr(i).u_true_pix          = g(i).u_true_pix;
    fr(i).v_true_pix          = g(i).v_true_pix;
end
end
