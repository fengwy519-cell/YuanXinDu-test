function [verdict, detail] = validate_nominal_deliverable(records, cfg, opts)
% validate_nominal_deliverable  (§6 nominal 验证, 替代退役的 umu-κ_θ/coverage/LUT 机器)
%
% 把已存 MC per-frame records 过【真实交付物链路】per_zpoint → per_feature_round
% (每 ray=每亚像素相位), 核交付物自报的 U(θ) 是否覆盖真实跨相位散布:
%   κ_θ_real = std_rays(θ̂) / mean_rays(U_kx_centroid)
%     ≲1 ⟹ 交付物 U(θ) 诚实(保守不低估) → PASS;
%     >1 ⟹ 交付物低估 → 需改 per_feature_round 权重 / 补 σ_model。
%
% 这是 nominal 验证的【正确口径】: 验交付物自己报告的量, 而非 MC 内部重实现的旁路量。
% 退役机器(compute_mc_coverage/compute_theta_slope_acceptance/...) 测的是 θ-无关的相位
% 相关偶 bias(pixel-locking, E13), 与交付物 θ 不确定度无关。
%
% 用法:
%   [v, d] = validate_nominal_deliverable(records, cfg);
%   [v, d] = validate_nominal_deliverable('output/mc_nominal/records_<ts>.mat', cfg);
%   [v, d] = validate_nominal_deliverable(records, cfg, struct('kappa_real_max',1.0,'verbose',true));
%
% 输入:
%   records  struct array (run_nominal_mc_matrix 输出) 或 .mat 路径 (含变量 'records')
%   cfg      项目 cfg
%   opts (可选):
%     .test_mode_str    'image' (默认; sens=p, 与探针一致, κ_θ_real 与 mode 无关) | 'object'
%     .kappa_real_max   κ_θ_real 上限 (默认 1.0; ≤此即交付物 U 诚实/保守)
%     .min_rays         每 pattern 最小通过 ray 数 (默认 10)
%     .verbose          打印每 pattern 表 (默认 true)
%
% 输出:
%   verdict struct: .pass, .worst_kappa_real, .kappa_real_max, .reason,
%                   .n_patterns, .per_pattern (pattern×axis 表)
%   detail  struct: .per_ray (每 ray 的 θ̂/U_kx/chi2/qc), .records_path
%
% 禁 inv (交付物链路内部已守); 不重新拟合 (复用 records 的单帧 fit)。

if nargin < 3 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'test_mode_str'),  opts.test_mode_str  = 'image'; end
if ~isfield(opts, 'kappa_real_max'), opts.kappa_real_max = 1.0;     end
if ~isfield(opts, 'min_rays'),       opts.min_rays       = 10;      end
if ~isfield(opts, 'verbose'),        opts.verbose        = true;    end

records_path = '';
if ischar(records) || (isstring(records) && isscalar(records))
    records_path = char(records);
    assert(exist(records_path, 'file') == 2, ...
        'validate_nominal_deliverable:no_file', 'records 文件不存在: %s', records_path);
    S = load(records_path, 'records');
    records = S.records;
end
assert(isstruct(records) && ~isempty(records), ...
    'validate_nominal_deliverable:bad_records', 'records 须非空 struct array');
assert(isfield(records, 'ray_idx'), ...
    'validate_nominal_deliverable:no_ray_idx', ...
    'records 缺 ray_idx (需 Step A 后的 build_mc_jobs); 老 records 不支持 per-phase 验证');

mode = opts.test_mode_str;
pats = unique({records.pattern});

if opts.verbose
    fprintf('\n  §6 真实交付物 per-phase 验证: κ_θ_real = std(θ̂) / mean(交付物 U_kx)\n');
    fprintf('  κθ_real ≲ %.2f ⟹ 交付物 U(θ) 诚实(保守不低估).\n', opts.kappa_real_max);
    fprintf('  %-4s %2s %5s %5s | %10s %10s %10s | %7s | %8s\n', ...
        'pat','ax','nOK','nFail','std_theta','mean_U','bias','chi2','κθ_real');
    fprintf('  ---------------------------------------------------------------------------------\n');
end

per_pattern = struct('pattern',{},'axis',{},'n_ok',{},'n_fail',{}, ...
    'std_theta_mrad',{},'mean_U_mrad',{},'bias_mrad',{},'mean_chi2_red',{},'kappa_real',{});
per_ray = struct('pattern',{},'ray_idx',{},'theta_x_mrad',{},'theta_y_mrad',{}, ...
    'U_x_mrad',{},'U_y_mrad',{},'chi2_u',{},'chi2_v',{},'qc_pass',{});
worst_kappa = 0;
pass = true;
reason_parts = {};

% 静音 per_feature_round 的 large_chi2 告警 (偶 bias 致 chi2≫5 是预期, 见 E13; save/restore)
ws = warning('off', 'wls_qr_fit:large_chi2');
restore_w = onCleanup(@() warning(ws));

for ip = 1:numel(pats)
    pat = pats{ip};
    rr  = records(strcmp({records.pattern}, pat));
    rays = unique(double([rr.ray_idx]));  rays = rays(rays > 0);
    TX=[]; TY=[]; UX=[]; UY=[]; C2u=[]; C2v=[]; nfail = 0;
    for r = rays(:).'
        rs = rr(double([rr.ray_idx]) == r);
        uz = unique([rs.z_mm]);
        zres_arr = [];
        for iz = 1:numel(uz)
            g  = rs([rs.z_mm] == uz(iz));
            fr = local_build_frames(g, mode);
            zr = per_zpoint(fr, cfg);
            zr.z_actual_mm  = uz(iz);
            zr.z_nominal_mm = uz(iz);
            if isempty(zres_arr), zres_arr = zr; else, zres_arr(end+1) = zr; end %#ok<AGROW>
        end
        fres = per_feature_round(zres_arr, mode, cfg);
        per_ray(end+1) = struct('pattern',pat,'ray_idx',r, ...
            'theta_x_mrad',fres.theta_x_raw_mrad,'theta_y_mrad',fres.theta_y_raw_mrad, ...
            'U_x_mrad',fres.U_theta_x_centroid_mrad,'U_y_mrad',fres.U_theta_y_centroid_mrad, ...
            'chi2_u',fres.chi2_red_u,'chi2_v',fres.chi2_red_v,'qc_pass',logical(fres.qc_pass)); %#ok<AGROW>
        if ~fres.qc_pass, nfail = nfail + 1; continue; end
        TX(end+1)=fres.theta_x_raw_mrad;        TY(end+1)=fres.theta_y_raw_mrad; %#ok<AGROW>
        UX(end+1)=fres.U_theta_x_centroid_mrad; UY(end+1)=fres.U_theta_y_centroid_mrad; %#ok<AGROW>
        C2u(end+1)=fres.chi2_red_u;             C2v(end+1)=fres.chi2_red_v; %#ok<AGROW>
    end
    for ax = {'u','v'}
        a = ax{1};
        if strcmp(a,'u'), T=TX; U=UX; C=C2u; else, T=TY; U=UY; C=C2v; end
        if numel(T) < 2, continue; end
        st = std(T); mu = mean(U); bi = mean(T); kr = st / max(eps, mu);
        per_pattern(end+1) = struct('pattern',pat,'axis',a,'n_ok',numel(T),'n_fail',nfail, ...
            'std_theta_mrad',st,'mean_U_mrad',mu,'bias_mrad',bi,'mean_chi2_red',mean(C), ...
            'kappa_real',kr); %#ok<AGROW>
        worst_kappa = max(worst_kappa, kr);
        if numel(T) < opts.min_rays
            pass = false;
            reason_parts{end+1} = sprintf('%s·%s n_ok=%d<%d', pat, a, numel(T), opts.min_rays); %#ok<AGROW>
        end
        if kr > opts.kappa_real_max
            pass = false;
            reason_parts{end+1} = sprintf('%s·%s κθ_real=%.2f>%.2f', pat, a, kr, opts.kappa_real_max); %#ok<AGROW>
        end
        if opts.verbose
            fprintf('  %-4s %2s %5d %5d | %10.4f %10.4f %+10.4f | %7.1f | %8.2f\n', ...
                pat, a, numel(T), nfail, st, mu, bi, mean(C), kr);
        end
    end
end

if isempty(per_pattern)
    pass = false;
    reason = '无 ray 数据 (records 为空或全部 per_feature_round fail)';
elseif pass
    reason = sprintf('PASS: 交付物 U(θ) 诚实 (worst κθ_real=%.2f ≤ %.2f); U(θ) 覆盖真实跨相位散布', ...
        worst_kappa, opts.kappa_real_max);
else
    reason = strjoin(reason_parts, '; ');
end

verdict = struct('pass', pass, 'worst_kappa_real', worst_kappa, ...
    'kappa_real_max', opts.kappa_real_max, 'reason', reason, ...
    'n_patterns', numel(pats), 'per_pattern', per_pattern);
detail = struct('per_ray', per_ray, 'records_path', records_path);

if opts.verbose
    fprintf('  ---------------------------------------------------------------------------------\n');
    fprintf('  验证: %s → %s\n', local_tf(pass), reason);
    fprintf('  (注: chi2≫1 是 pixel-locking 偶 bias 进残差所致, 已被 √chi2 缩放计入 U, 见 E13.)\n\n');
end

end


% =========================================================================
function fr = local_build_frames(g, mode)
% MC records(单 (ray,z) 的多帧) → per_zpoint 所需 frame_result schema.
% sigma_center ← sigma_fit (raw Hessian σ, 与真实管线一致; 非 κ-inflated sigma_used).
n = numel(g);
tmpl = struct('u_c_pix',NaN,'v_c_pix',NaN, ...
    'sigma_center_u_pix',NaN,'sigma_center_v_pix',NaN, ...
    'qc_pass',false,'qc_reason','ok', ...
    'zone_id_str','','feature_id','','round_id',1,'test_mode_str',mode, ...
    'has_truth',false,'u_true_pix',NaN,'v_true_pix',NaN);
fr = repmat(tmpl, n, 1);
for i = 1:n
    fr(i).u_c_pix            = g(i).u_fit_pix;
    fr(i).v_c_pix            = g(i).v_fit_pix;
    fr(i).sigma_center_u_pix = g(i).sigma_fit_u_pix;
    fr(i).sigma_center_v_pix = g(i).sigma_fit_v_pix;
    fr(i).qc_pass           = logical(g(i).success);
    fr(i).zone_id_str       = g(i).pattern;
    fr(i).feature_id        = g(i).pattern;
    fr(i).has_truth         = true;
    fr(i).u_true_pix        = g(i).u_true_pix;
    fr(i).v_true_pix        = g(i).v_true_pix;
end
end


function s = local_tf(tf)
if tf, s = 'PASS'; else, s = 'FAIL'; end
end
