function out = probe_template_pixel_locking(pattern_name, theta_list_mrad, cfg, opts)
% probe_template_pixel_locking  隔离诊断:模板法在亚像素位移下是否 pixel-locking,
%   并区分两种失效机理 —— H1「目标函数极小被渲染 ripple 推离真值(根本性)」 vs
%   H2「极小仍在真值,但优化器从整数初值被困在局部极小(可用多起点/换解算器修)」。
%
% 背景(SIMULATION_RESULTS §2.2):远心度 θ 在离焦 z 上产生的质心位移极小
%   (规格 0.20 mrad,object 侧,M=−1,p=2.5 → ±1.5mm 上仅 ±0.12 px)。模板在有限抗锯齿
%   (aa)下渲染 → J(u_c,v_c) 出现周期 1px 的 ripple → 整数栅格上有寄生局部极小 →
%   质心被"锁",压平亚像素斜率 → 反算 θ̂ ≪ θ(低估/漏检)。本探针绕开全流水线与 legacy,
%   直接对 simulate_feature_patch + fit_template_center 扫"注入 θ → 逐 z 真中心"。
%
% 用法(Octave 也能跑;Octave 需先 `pkg load image` 提供 fspecial+normxcorr2):
%   out = probe_template_pixel_locking();                       % 默认 A3, θ=[0.2 0.5 1 2]
%   % 稳定增益(多帧平均)+ 解算器对比:
%   probe_template_pixel_locking('A3',[0.2 1.0],cfg_default(),struct('solver','lsqnonlin','N_frame',10));
%   % H1/H2 判别:把初值放在"真值"上,看是否留在真值(detail 打印逐 z):
%   probe_template_pixel_locking('A3',[0.2],cfg_default(),struct('init_mode','truth','detail',true));
%   % 抗锯齿:
%   probe_template_pixel_locking('A3',[0.2 1.0],cfg_default(),struct('aa_factor',10,'N_frame',10));
%
% 输入:
%   pattern_name     char, 默认 'A3'
%   theta_list_mrad  注入 θ_x 向量 (mrad), 默认 [0.2 0.5 1.0 2.0](位移 0.12→1.2px)
%   cfg              默认 cfg_default()
%   opts             (可选):
%     .N_frame        每 z 帧数(取均值), 默认 1; 看稳定增益用 5/10
%     .solver         'lm'(默认, 手写, Octave 也能跑) | 'lsqnonlin'(MATLAB 流水线同款)
%     .aa_factor      覆盖模板 template_aa_factor(默认 4); 提高=更细=ripple 更浅
%     .use_ncc        默认 false
%     .init_mode      'center'(默认, 初值=patch 中心=整数像素=流水线同款)
%                     'truth'(初值=真中心; 用于 H1/H2 判别: 留住=truth 是极小=H2)
%                     'offset'(初值=中心+init_offset_pix; 多起点/离格点)
%     .init_offset_pix 默认 0(init_mode='offset' 时生效)
%     .detail         默认 false; true=逐 z 打印 u_true/<u_fit>/Δinit/exitflag/n_iter
%     .verbose        默认 true
%
% 输出 out: .pattern .theta_true_mrad .max_shift_px .theta_hat_mrad .gain
%           .u_fit(nT×n_z) .u_true(nT×n_z) .exitflag(nT×n_z) .n_iter(nT×n_z) .init_mode
%
% 判读:
%   - gain(θ=0.20) 须 ≈1、|bias|<0.01 才算"模板可测"。
%   - init_mode='truth' 下 Δinit(=u_fit−u_true)≈0 → 真值是极小(H2, 可修);
%     若系统性偏向整数(N/2) → 极小被推离(H1, 根本性, 需 aa↑/匹配渲染)。
%   - lsqnonlin n_iter≈0/1 且 Δinit≈0 → 优化器没迈步(被局部极小困住)。

if nargin < 1 || isempty(pattern_name),    pattern_name = 'A3'; end
if nargin < 2 || isempty(theta_list_mrad), theta_list_mrad = [0.2 0.5 1.0 2.0]; end
if nargin < 3 || isempty(cfg),             cfg = cfg_default(); end
if nargin < 4, opts = struct(); end
if ~isfield(opts,'N_frame'),         opts.N_frame  = 1;        end
if ~isfield(opts,'use_ncc'),         opts.use_ncc  = false;    end
if ~isfield(opts,'solver'),          opts.solver   = 'lm';     end
if ~isfield(opts,'init_mode'),       opts.init_mode = 'center'; end
if ~isfield(opts,'init_offset_pix'), opts.init_offset_pix = 0;  end
if ~isfield(opts,'detail'),          opts.detail   = false;    end
if ~isfield(opts,'verbose'),         opts.verbose  = true;     end

spec  = build_feature_spec(pattern_name, cfg);
N_pix = compute_feature_window_pix(spec, cfg);
z     = cfg.z_nominal_mm(:)';
sens  = cfg.p_um_per_pix / cfg.M_dimless;        % object 侧 p/M
v0    = N_pix/2;
fid_feat = pattern_name_to_id_local(pattern_name);

fopts = struct('solver', opts.solver, 'use_ncc_init', opts.use_ncc, 'verbose', false);
if isfield(opts,'aa_factor'), fopts.template_aa_factor = opts.aa_factor; end
aa_str = '4(默认)'; if isfield(opts,'aa_factor'), aa_str = num2str(opts.aa_factor); end

nT = numel(theta_list_mrad);
theta_hat = nan(nT,1); gain = nan(nT,1); max_shift = nan(nT,1);
u_fit_all = nan(nT, numel(z)); u_true_all = nan(nT, numel(z));
exitflag_all = nan(nT, numel(z)); niter_all = nan(nT, numel(z));

for it = 1:nT
    th = theta_list_mrad(it);
    uf = nan(1, numel(z));
    if opts.detail
        fprintf('\n  [detail θ=%.2f solver=%s aa=%s init=%s]  z  u_true  <u_fit>  Δinit  exit  iter\n', ...
            th, opts.solver, aa_str, opts.init_mode);
    end
    for i = 1:numel(z)
        u_true = N_pix/2 + cfg.M_dimless * (th * z(i)) / cfg.p_um_per_pix;
        switch lower(opts.init_mode)
            case 'truth',  u_init = u_true;                       % 诊断: 真值是否为极小
            case 'offset', u_init = N_pix/2 + opts.init_offset_pix;
            otherwise,     u_init = N_pix/2;                      % center(流水线同款)
        end
        ufi = nan(1, opts.N_frame); ef = NaN; ni = NaN;
        for fr = 1:opts.N_frame
            seed = uint32(cfg.run_seed + 1e4*(i-1) + fr + 1e6*fid_feat);
            params = struct('u_true_pix',u_true,'v_true_pix',N_pix/2,'z_defocus_mm',z(i), ...
                'bg_DN',cfg.sim_default_bg_DN,'bg_tilt_u_DN_per_pix',0,'bg_tilt_v_DN_per_pix',0, ...
                'sigma_noise_DN',cfg.sim_default_sigma_noise_DN,'window_size_pix',N_pix,'seed',seed);
            patch = simulate_feature_patch(spec, params, cfg);
            r = fit_template_center(patch.I_DN, spec, u_init, v0, z(i), cfg, fopts);
            ufi(fr) = r.u_fit_pix;
            if fr == 1, ef = r.exitflag; ni = r.n_iter; end
        end
        uf(i) = mean(ufi);
        u_true_all(it,i) = u_true; exitflag_all(it,i) = ef; niter_all(it,i) = ni;
        if opts.detail
            fprintf('   %+4.1f  %9.4f  %9.4f  %+7.4f   %2d   %3d\n', ...
                z(i), u_true, uf(i), uf(i)-u_init, ef, ni);
        end
    end
    u_fit_all(it,:) = uf;
    pf = polyfit(z, uf, 1);
    theta_hat(it) = pf(1) * sens;
    gain(it)      = theta_hat(it) / th;
    max_shift(it) = abs(cfg.M_dimless * (th * max(abs(z))) / cfg.p_um_per_pix);
end

out = struct('pattern', pattern_name, 'theta_true_mrad', theta_list_mrad(:), ...
    'max_shift_px', max_shift, 'theta_hat_mrad', theta_hat, 'gain', gain, ...
    'u_fit', u_fit_all, 'u_true', u_true_all, 'exitflag', exitflag_all, ...
    'n_iter', niter_all, 'init_mode', opts.init_mode);

if opts.verbose
    fprintf('\n[pixel-locking 探针] pattern=%s  N_frame=%d  solver=%s  aa=%s  init=%s  NCC=%d\n', ...
        pattern_name, opts.N_frame, opts.solver, aa_str, opts.init_mode, opts.use_ncc);
    fprintf('  注入θ(mrad)  最大位移(px)   θ̂(mrad)    增益θ̂/θ\n');
    for it = 1:nT
        fprintf('  %8.2f     %8.3f     %8.4f    %.2f\n', ...
            theta_list_mrad(it), max_shift(it), theta_hat(it), gain(it));
    end
    fprintf('  判读: 增益须在规格 0.20mrad 处 ≈1 才可测; init=truth 时 Δinit≈0 ⇒ 真值是极小(可修)。\n');
end
end


function fid = pattern_name_to_id_local(p)
map = struct('A1',1,'A2',2,'A3',3,'A4',4,'B1',5,'B2',6,'B3',7,'B4',8,'B5',9);
if ~isfield(map, p), error('probe_template_pixel_locking:bad_pattern', 'unknown %s', p); end
fid = map.(p);
end
