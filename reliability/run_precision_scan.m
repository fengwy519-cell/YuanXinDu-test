function out = run_precision_scan(mode, opts)
% run_precision_scan  分层精度扫描 —— 一次给出三层精度:
%   L1 单帧质心 (px) · L2 单 Z 均值 (px, 当前 N_frame) · L3 远心度 (mrad, σ_θ/U/bias)
%
% 五种扫描 (mode):
%   'z'       固定 pattern, 扫 z —— 看 L1/L2 随离焦怎么退化 + σ_θ 随对称 z-范围怎么变
%             (给"z 扫描范围怎么定"的依据: 杠杆 √Szz vs 大|z|模糊 的权衡)
%   'pattern' 固定条件, 扫多 pattern —— 相同条件下谁最准 (比 L3 σ_θ/U)
%   'nframe'  固定 pattern, 扫 N_frame —— 要多少帧把 U_k2 压到目标
%   'noise'   固定 pattern, 扫 sigma_noise_DN —— 噪声鲁棒性 / 达标边界
%   'theta'   固定 pattern, 扫注入 θ —— 准确度 (增益 θ̂/θ 与 bias=θ̂−θ_true)
%
% 用法 (本机 MATLAB; 走真实 simulate→fit, 较慢):
%   out = run_precision_scan('z',      struct('pattern','A2'));
%   out = run_precision_scan('pattern',struct('patterns',{{'A1','A2','A3','B3'}}));
%   out = run_precision_scan('nframe', struct('pattern','A2','nframe_list',[5 10 20 50 100]));
%   out = run_precision_scan('noise',  struct('pattern','A2','noise_list',[5 10 20 40 80]));
%   out = run_precision_scan('theta',  struct('pattern','A2','theta_list',[0 .05 .1 .15 .2]));
%
% 通用 opts (均有默认):
%   .cfg / .pattern / .patterns / .z_list / .N_frame / .nframe_list / .noise_list / .theta_list
%   .sigma_noise_DN
%   .truth_theta_x_mrad/.._y  注入真值 (默认 0 → bias 即"伪斜率"; ≠0 → 测恢复, bias=θ̂−θ_true)
%   .U_target_k2_mrad (默认 cfg.U_raw_target_k2_mrad 或 0.05) / .seed_base / .verbose
%
% 输出 out: .mode + 按模式:
%   'z'      : .per_z, .vs_range (abs_z_mm/n_z/sigma_theta_x/y), .recommend_abs_z_mm
%   'pattern': .rows (pattern/sigma_frame_z0/sigma_zmean_z0/sigma_theta_x/U_k2/bias)
%   'nframe' : .rows (N_frame/sigma_theta_x/U_k2), .N_required
%   'noise'  : .rows (sigma_noise_DN/sigma_theta_x/U_k2)
%   'theta'  : .rows (theta_true_mrad/theta_x_hat_mrad/bias_theta_x_mrad/sigma_theta_x/U_k2)

if nargin < 2, opts = struct(); end
if isfield(opts,'cfg') && ~isempty(opts.cfg), cfg = opts.cfg; else, cfg = cfg_default(); end
if ~isfield(opts,'pattern'),        opts.pattern = 'A2'; end
if ~isfield(opts,'patterns'),       opts.patterns = {'A1','A2','A3','B3'}; end
if ~isfield(opts,'z_list') || isempty(opts.z_list), opts.z_list = cfg.z_nominal_mm(:)'; end
if ~isfield(opts,'N_frame'),        opts.N_frame = cfg.N_frame; end
if ~isfield(opts,'nframe_list'),    opts.nframe_list = [5 10 20 50 100]; end
if ~isfield(opts,'noise_list'),     opts.noise_list = [5 10 20 40 80]; end
if ~isfield(opts,'theta_list'),     opts.theta_list = [0 0.05 0.10 0.15 0.20]; end
if ~isfield(opts,'sigma_noise_DN'), opts.sigma_noise_DN = cfg.sim_default_sigma_noise_DN; end
if ~isfield(opts,'truth_theta_x_mrad'), opts.truth_theta_x_mrad = 0; end
if ~isfield(opts,'truth_theta_y_mrad'), opts.truth_theta_y_mrad = 0; end
if ~isfield(opts,'seed_base'),      opts.seed_base = cfg.run_seed; end
if ~isfield(opts,'verbose'),        opts.verbose = true; end
if isfield(cfg,'U_raw_target_k2_mrad'), Utgt = cfg.U_raw_target_k2_mrad; else, Utgt = 0.05; end
if ~isfield(opts,'U_target_k2_mrad'), opts.U_target_k2_mrad = Utgt; end

sens = abs(cfg.p_um_per_pix / cfg.M_dimless);     % object-side |灵敏度|
out = struct('mode', mode);

switch lower(mode)
% ============================================================ 'z'
case 'z'
    res = local_run(opts.pattern, cfg, opts, opts.N_frame, opts.z_list);
    m = precision_metrics_from_zres(res.all_zres_last_round);
    out.per_z = m;
    zr = res.all_zres_last_round;
    absz = sort(unique(round(abs(m.z_mm(:)') * 1e3) / 1e3));
    Zr=[]; nz=[]; stx=[]; sty=[];
    for Z = absz
        keep = false(numel(zr),1);
        for j=1:numel(zr), keep(j) = zr(j).qc_pass && abs(zr(j).z_actual_mm) <= Z + 1e-9; end
        sub = zr(keep);
        if numel(sub) < 3, continue; end
        fr = per_feature_round(sub, 'object', cfg);
        if ~fr.qc_pass, continue; end
        Zr(end+1,1)=Z; nz(end+1,1)=fr.N_z_used;                                   %#ok<AGROW>
        stx(end+1,1)=sens*fr.u_kx_pix_per_mm; sty(end+1,1)=sens*fr.u_ky_pix_per_mm; %#ok<AGROW>
    end
    out.vs_range = struct('abs_z_mm',Zr,'n_z',nz,'sigma_theta_x_mrad',stx,'sigma_theta_y_mrad',sty);
    if ~isempty(stx), [~,ix]=min(stx); out.recommend_abs_z_mm = Zr(ix); else, out.recommend_abs_z_mm = NaN; end
    if opts.verbose
        fprintf('\n[精度 vs z]  pattern=%s  N_frame=%d  σ_noise=%dDN\n', opts.pattern, opts.N_frame, opts.sigma_noise_DN);
        fprintf('  z(mm)  σ_frame_u(px)  σ_zmean_u(px)  N_eff\n');
        for i=1:numel(m.z_mm)
            fprintf('  %+5.2f   %9.4f      %9.5f     %4.1f\n', m.z_mm(i), m.sigma_frame_u_px(i), m.sigma_zmean_u_px(i), m.N_eff_u(i));
        end
        fprintf('  --- σ_θ vs 对称半幅 |z|≤Z (杠杆 √Szz vs 大|z|模糊 的权衡) ---\n');
        for i=1:numel(Zr)
            fprintf('  Z=%.2f (n_z=%d): σ_θx=%.4f σ_θy=%.4f mrad\n', Zr(i), nz(i), stx(i), sty(i));
        end
        fprintf('  → 推荐对称半幅 ≈ %.2f mm (σ_θ 最小)\n', out.recommend_abs_z_mm);
    end

% ============================================================ 'pattern'
case 'pattern'
    pats = opts.patterns;
    rows = repmat(empty_row(), 0, 1);
    for i=1:numel(pats)
        res = local_run(pats{i}, cfg, opts, opts.N_frame, opts.z_list);
        r = metrics_L3(res, cfg, opts, pats{i});
        m = precision_metrics_from_zres(res.all_zres_last_round);
        if ~isempty(m.z_mm)
            [~,iz0] = min(abs(m.z_mm));
            r.sigma_frame_z0_px = m.sigma_frame_u_px(iz0);
            r.sigma_zmean_z0_px = m.sigma_zmean_u_px(iz0);
        end
        rows(end+1) = r; %#ok<AGROW>
    end
    out.rows = rows;
    if opts.verbose
        fprintf('\n[精度 vs pattern]  N_frame=%d  σ_noise=%dDN  z=[%s]\n', opts.N_frame, opts.sigma_noise_DN, num2str(opts.z_list));
        fprintf('  pat  σ_frame@z0(px) σ_zmean@z0(px)  σ_θx(mrad)  U_k2(mrad)  bias_θx(mrad)  qc\n');
        for i=1:numel(rows)
            r=rows(i);
            fprintf('  %-3s   %9.4f     %9.5f    %8.4f   %8.4f   %+9.4f    %d\n', ...
                r.pattern, r.sigma_frame_z0_px, r.sigma_zmean_z0_px, r.sigma_theta_x_mrad, r.U_k2_mrad, r.bias_theta_x_mrad, r.qc_pass);
        end
    end

% ============================================================ 'nframe'
case 'nframe'
    Ns = opts.nframe_list;
    rows = repmat(empty_row(), 0, 1); Nreq = NaN;
    for i=1:numel(Ns)
        res = local_run(opts.pattern, cfg, opts, Ns(i), opts.z_list);
        r = metrics_L3(res, cfg, opts, opts.pattern);
        r.N_frame = Ns(i);
        rows(end+1) = r; %#ok<AGROW>
        if isnan(Nreq) && r.qc_pass && r.U_k2_mrad <= opts.U_target_k2_mrad, Nreq = Ns(i); end
    end
    out.rows = rows; out.N_required = Nreq;
    if opts.verbose
        fprintf('\n[精度 vs N_frame]  pattern=%s  σ_noise=%dDN  U 目标=%.3f mrad(k=2)\n', opts.pattern, opts.sigma_noise_DN, opts.U_target_k2_mrad);
        fprintf('  N_frame   σ_θx(mrad)   U_k2(mrad)   达标\n');
        for i=1:numel(rows)
            r=rows(i); hit=''; if r.qc_pass && r.U_k2_mrad<=opts.U_target_k2_mrad, hit='Y'; end
            fprintf('  %5d     %8.4f    %8.4f     %s\n', r.N_frame, r.sigma_theta_x_mrad, r.U_k2_mrad, hit);
        end
        fprintf('  → N_required(U_k2<=%.3f) = %s\n', opts.U_target_k2_mrad, num2str(out.N_required));
    end

% ============================================================ 'noise'  (噪声鲁棒性)
case 'noise'
    Vs = opts.noise_list; rows = repmat(empty_row(), 0, 1);
    for i=1:numel(Vs)
        o = opts; o.sigma_noise_DN = Vs(i);
        res = local_run(opts.pattern, cfg, o, opts.N_frame, opts.z_list);
        r = metrics_L3(res, cfg, o, opts.pattern); r.sigma_noise_DN = Vs(i);
        rows(end+1) = r; %#ok<AGROW>
    end
    out.rows = rows;
    if opts.verbose
        fprintf('\n[精度 vs 噪声]  pattern=%s  N_frame=%d  z=[%s]\n', opts.pattern, opts.N_frame, num2str(opts.z_list));
        fprintf('  σ_noise(DN)   σ_θx(mrad)   U_k2(mrad)   达标\n');
        for i=1:numel(rows)
            r=rows(i); hit=''; if r.qc_pass && r.U_k2_mrad<=opts.U_target_k2_mrad, hit='Y'; end
            fprintf('  %8d      %8.4f    %8.4f     %s\n', r.sigma_noise_DN, r.sigma_theta_x_mrad, r.U_k2_mrad, hit);
        end
    end

% ============================================================ 'theta'  (近规格 θ 恢复 / 增益)
case 'theta'
    Vs = opts.theta_list; rows = repmat(empty_row(), 0, 1);
    for i=1:numel(Vs)
        o = opts; o.truth_theta_x_mrad = Vs(i);
        res = local_run(opts.pattern, cfg, o, opts.N_frame, opts.z_list);
        r = metrics_L3(res, cfg, o, opts.pattern); r.theta_true_mrad = Vs(i);
        rows(end+1) = r; %#ok<AGROW>
    end
    out.rows = rows;
    if opts.verbose
        fprintf('\n[θ 恢复]  pattern=%s  N_frame=%d  σ_noise=%dDN  z=[%s]\n', opts.pattern, opts.N_frame, opts.sigma_noise_DN, num2str(opts.z_list));
        fprintf('  θ_注入   θ̂_x(mrad)   bias(mrad)   σ_θx     U_k2     达标\n');
        for i=1:numel(rows)
            r=rows(i); hit=''; if r.qc_pass && r.U_k2_mrad<=opts.U_target_k2_mrad, hit='Y'; end
            fprintf('  %6.3f   %8.4f    %+8.4f   %.4f   %.4f   %s\n', r.theta_true_mrad, r.theta_x_hat_mrad, r.bias_theta_x_mrad, r.sigma_theta_x_mrad, r.U_k2_mrad, hit);
        end
    end

otherwise
    error('run_precision_scan:bad_mode', "mode must be 'z' | 'pattern' | 'nframe' | 'noise' | 'theta'");
end
end


% =================== helpers ===================
function res = local_run(pattern, cfg, opts, N_frame, z_list)
% 用自定义 z_list / N_frame / 噪声 / 真值跑一次真实流水线 (不出图, 不跑 verdict)。
cfg_run = cfg;
cfg_run.z_nominal_mm = z_list(:)';
cfg_run.sim_default_sigma_noise_DN = opts.sigma_noise_DN;
if isfield(cfg,'sensor_center_u_pix'), uc=cfg.sensor_center_u_pix; else, uc=2560; end
if isfield(cfg,'sensor_center_v_pix'), vc=cfg.sensor_center_v_pix; else, vc=2560; end
field_uv = struct('u_sensor_pix',uc,'v_sensor_pix',vc,'field_id',0);
truth = struct('theta_x_obj_truth_mrad',opts.truth_theta_x_mrad, ...
               'theta_y_obj_truth_mrad',opts.truth_theta_y_mrad, ...
               'stage_apparent_x_mrad',0,'stage_apparent_y_mrad',0,'test_mode_str','object');
ropts = struct('N_frame',N_frame,'N_z',numel(z_list),'N_z_min',min(3,numel(z_list)), ...
               'seed_base',opts.seed_base,'viz_level','low','full_pipeline',false,'verbose',false);
ws = warning('off','wls_qr_fit:large_chi2'); restore_w = onCleanup(@() warning(ws)); %#ok<NASGU>
res = run_pattern_telecentricity(pattern, field_uv, truth, cfg_run, ropts);
end

function r = metrics_L3(res, cfg, opts, pattern)
% L3 远心度精度 + bias。
r = empty_row(); r.pattern = pattern;
if isfield(res,'qc_pass') && res.qc_pass && ~isempty(res.all_fres) && res.all_fres(1).qc_pass
    U = compute_uncertainty_raw(res.all_fres(1), cfg);
    r.theta_x_hat_mrad   = res.theta_x_recovered_mrad;
    r.sigma_theta_x_mrad = res.sigma_theta_x_mrad;
    r.sigma_theta_y_mrad = res.sigma_theta_y_mrad;
    r.U_k2_mrad          = U.U_raw_k2_mrad;
    r.bias_theta_x_mrad  = res.theta_x_recovered_mrad - opts.truth_theta_x_mrad;
    r.bias_theta_y_mrad  = res.theta_y_recovered_mrad - opts.truth_theta_y_mrad;
    r.qc_pass = true;
end
end

function r = empty_row()
% 单行模板 (1×1, 全 NaN/false)。累积用 repmat(empty_row(),0,1) 起步。
r = struct('pattern','', 'N_frame',NaN, 'sigma_noise_DN',NaN, 'theta_true_mrad',NaN, ...
    'sigma_frame_z0_px',NaN, 'sigma_zmean_z0_px',NaN, ...
    'theta_x_hat_mrad',NaN, 'sigma_theta_x_mrad',NaN, 'sigma_theta_y_mrad',NaN, ...
    'U_k2_mrad',NaN, 'bias_theta_x_mrad',NaN, 'bias_theta_y_mrad',NaN, 'qc_pass',false);
end
