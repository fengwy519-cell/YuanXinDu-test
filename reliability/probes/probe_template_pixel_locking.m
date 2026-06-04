function out = probe_template_pixel_locking(pattern_name, theta_list_mrad, cfg, opts)
% probe_template_pixel_locking  隔离诊断:模板法在亚像素位移下是否 pixel-locking。
%
% 背景(SIMULATION_RESULTS §2.2):远心度 θ 在离焦 z 上产生的质心位移极小
%   (规格 0.20 mrad,object 侧,M=−1,p=2.5 → ±1.5mm 上仅 ±0.12 px)。模板拟合
%   会把质心"锁"向整数像素初值,压平这条亚像素斜率 → 反算 θ̂ ≪ θ(低估/漏检)。
% 本探针**绕开全流水线与 legacy**(legacy 的 lsqnonlin/optimoptions 在 Octave 跑不了),
%   直接对 simulate_feature_patch + fit_template_center 扫"注入 θ → 逐 z 真中心",
%   用手写 LM(solver='lm',走 backslash)拟合,看增益 θ̂/θ 随位移如何变化。
%   **pixel-locking 指纹 = 增益随位移增大而升向 1**(小位移锁死、大位移跨整像素才跟上)。
%
% 用法(Octave 也能跑;Octave 需先 `pkg load image` 提供 fspecial+normxcorr2):
%   out = probe_template_pixel_locking();                       % 默认 A3, θ=[0.2 0.5 1.0 2.0]
%   out = probe_template_pixel_locking('A3', [0 0.05 0.1 0.15 0.2]);
%   cfg=cfg_default(); cfg.template_aa_factor_probe=8;          % 试更细模板(抗 locking)
%   out = probe_template_pixel_locking('A3', [0.2 0.5 1 2], cfg, struct('aa_factor',8));
%
% 输入:
%   pattern_name     char, 默认 'A3'
%   theta_list_mrad  注入 θ_x 向量 (mrad), 默认 [0.2 0.5 1.0 2.0](跨 0.12→1.2px)
%   cfg              默认 cfg_default()
%   opts             (可选) .N_frame(默认1,每z取均值) .use_ncc(默认false)
%                    .solver(默认'lm') .aa_factor(覆盖模板 template_aa_factor)
%                    .verbose(默认true)
%
% 输出 out: .pattern .theta_true_mrad .max_shift_px .theta_hat_mrad .gain .u_fit(矩阵)
%
% 判读:gain(θ=规格 0.20) 应 ≈1、|bias|<0.01 才算"模板可测"。当前(2026-06)
%   A3 单帧 LM 增益 0.70(全流水线 lsqnonlin 更狠到 ≈0)→ 不可用,见 IMPROVEMENT_PLAN §1.1。

if nargin < 1 || isempty(pattern_name),    pattern_name = 'A3'; end
if nargin < 2 || isempty(theta_list_mrad), theta_list_mrad = [0.2 0.5 1.0 2.0]; end
if nargin < 3 || isempty(cfg),             cfg = cfg_default(); end
if nargin < 4, opts = struct(); end
if ~isfield(opts,'N_frame'),  opts.N_frame  = 1;     end
if ~isfield(opts,'use_ncc'),  opts.use_ncc  = false; end
if ~isfield(opts,'solver'),   opts.solver   = 'lm';  end
if ~isfield(opts,'verbose'),  opts.verbose  = true;  end

spec  = build_feature_spec(pattern_name, cfg);
N_pix = compute_feature_window_pix(spec, cfg);
z     = cfg.z_nominal_mm(:)';
sens  = cfg.p_um_per_pix / cfg.M_dimless;        % object 侧 p/M
u0    = N_pix/2; v0 = N_pix/2;                   % 初值 = patch 几何中心(整数像素)
fid_feat = pattern_name_to_id_local(pattern_name);

fopts = struct('solver', opts.solver, 'use_ncc_init', opts.use_ncc, 'verbose', false);
if isfield(opts,'aa_factor'), fopts.template_aa_factor = opts.aa_factor; end

nT = numel(theta_list_mrad);
theta_hat = nan(nT,1); gain = nan(nT,1); max_shift = nan(nT,1);
u_fit_all = nan(nT, numel(z));

for it = 1:nT
    th = theta_list_mrad(it);
    uf = nan(1, numel(z));
    for i = 1:numel(z)
        u_true = N_pix/2 + cfg.M_dimless * (th * z(i)) / cfg.p_um_per_pix;
        ufi = nan(1, opts.N_frame);
        for fr = 1:opts.N_frame
            seed = uint32(cfg.run_seed + 1e4*(i-1) + fr + 1e6*fid_feat);
            params = struct('u_true_pix',u_true,'v_true_pix',N_pix/2,'z_defocus_mm',z(i), ...
                'bg_DN',cfg.sim_default_bg_DN,'bg_tilt_u_DN_per_pix',0,'bg_tilt_v_DN_per_pix',0, ...
                'sigma_noise_DN',cfg.sim_default_sigma_noise_DN,'window_size_pix',N_pix,'seed',seed);
            patch = simulate_feature_patch(spec, params, cfg);
            r = fit_template_center(patch.I_DN, spec, u0, v0, z(i), cfg, fopts);
            ufi(fr) = r.u_fit_pix;
        end
        uf(i) = mean(ufi);
    end
    u_fit_all(it,:) = uf;
    pf = polyfit(z, uf, 1);
    theta_hat(it) = pf(1) * sens;
    gain(it)      = theta_hat(it) / th;
    max_shift(it) = abs(cfg.M_dimless * (th * max(abs(z))) / cfg.p_um_per_pix);
end

out = struct('pattern', pattern_name, 'theta_true_mrad', theta_list_mrad(:), ...
    'max_shift_px', max_shift, 'theta_hat_mrad', theta_hat, 'gain', gain, 'u_fit', u_fit_all);

if opts.verbose
    fprintf('\n[pixel-locking 探针] pattern=%s  N_frame=%d  solver=%s  NCC=%d\n', ...
        pattern_name, opts.N_frame, opts.solver, opts.use_ncc);
    fprintf('  注入θ(mrad)  最大位移(px)   θ̂(mrad)    增益θ̂/θ\n');
    for it = 1:nT
        fprintf('  %8.2f     %8.3f     %8.4f    %.2f\n', ...
            theta_list_mrad(it), max_shift(it), theta_hat(it), gain(it));
    end
    fprintf('  判读: 增益随位移升向 1 = pixel-locking; 规格 0.20mrad 处增益须 ≈1 才可测。\n');
end
end


function fid = pattern_name_to_id_local(p)
map = struct('A1',1,'A2',2,'A3',3,'A4',4,'B1',5,'B2',6,'B3',7,'B4',8,'B5',9);
if ~isfield(map, p), error('probe_template_pixel_locking:bad_pattern', 'unknown %s', p); end
fid = map.(p);
end
