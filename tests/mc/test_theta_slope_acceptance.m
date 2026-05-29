function test_theta_slope_acceptance(test_output_dir_base)
% test_theta_slope_acceptance  (Task 5E Step B) compute_theta_slope_acceptance 单测
%
% 用合成 records (σ_used 与实际散布一致) 验公式与判定逻辑, 不跑真实 fit (<5s).
% Step B 增强后: 验证 systematic/noise 分解 + N_frame 折算 (gate 用折算量).
%
%   T1  slope 恢复 (纯 systematic): 注入精确斜率 k → θ_fake=sens·k; sys≈θ, noise≈0,
%       Nframe 折算≈1frame; θ=0.003<0.005 → zero_slope_pass
%   T2  slope 超门 (sys): θ=0.010 → Nframe 折算>0.005 → zero_slope_pass=false
%   T3  纯 noise + N_frame 折算 + chi2: σ_used=σ → chi2_red≈1; 1frame RMS>0.005 但
%       Nframe=10 折算<0.005 → 折算让 zero_slope 由 FAIL 翻 PASS; acceptance_pass=true
%   T4  chi2 超门: σ_used=σ/2 → chi2_red≈4 → chi2_pass=false
%   T5  coverage 非阻塞: T3 式 PASS + 低 cov → coverage_aux_pass=false 但 acceptance_pass=true
%   T6  WLS 加权: 大 σ_used 的 z 点被降权 (slope 不被 outlier 主导)
%   T7  缺 ray_idx → 报错
%   T8  systematic/noise 分解: combo (已知 k + 已知 σ) → theta_sys≈sens·k,
%       theta_noise_1f≈sens·σ/sqrt(Σ(z-z̄)²) (解析, 紧容差)

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end

    cfg = cfg_default();
    sens = cfg.p_um_per_pix;              % 2.5 um/pix
    z_vec = [-1.5, -0.5, 0, 0.5, 1.5];
    Szz = sum((z_vec - mean(z_vec)) .^ 2); % = 5
    crit = {'A3','A4','B3'};
    Nf = 10;                               % cfg.N_frame 默认
    aopt = struct('n_frame_avg', Nf);      % 显式传, 不依赖 cfg.N_frame

    %% ===== T1: slope 恢复 (纯 systematic) =====
    k0 = 0.003 / sens;                     % θ_sys = sens*k0 = 0.003 mrad (< 0.005)
    recs = mk_dataset(crit, z_vec, 20, 'sys', struct('kx',k0,'ky',0,'sigma',1e-6), 11);
    [v1, d1] = compute_theta_slope_acceptance(recs, [], cfg, aopt);
    a3 = d1.per_pattern_theta(strcmp({d1.per_pattern_theta.pattern},'A3'));
    assert(abs(a3.rms_x_mrad - 0.003) < 1e-5, sprintf('T1: rms1f_x=%.6f exp 0.003', a3.rms_x_mrad));
    assert(abs(a3.theta_sys_x_mrad - 0.003) < 1e-4, sprintf('T1: sys_x=%.6f exp 0.003', a3.theta_sys_x_mrad));
    assert(a3.theta_noise_1f_x_mrad < 1e-3, 'T1: noise≈0 (σ_used 极小)');
    assert(abs(a3.rms_x_nframe_mrad - 0.003) < 1e-4, 'T1: 纯 sys → Nframe 折算≈1frame');
    assert(v1.zero_slope_pass, 'T1: 0.003<0.005 应 zero_slope_pass');
    fprintf('  T1 slope 恢复(sys):   θ_sys_x=%.4f noise≈%.5f Nframe=%.4f zero_slope_pass  PASS\n', ...
        a3.theta_sys_x_mrad, a3.theta_noise_1f_x_mrad, a3.rms_x_nframe_mrad);

    %% ===== T2: slope 超门 (sys) =====
    k_big = 0.010 / sens;                  % θ_sys = 0.010 > 0.005
    recs2 = mk_dataset(crit, z_vec, 20, 'sys', struct('kx',k_big,'ky',0,'sigma',1e-6), 12);
    v2 = compute_theta_slope_acceptance(recs2, [], cfg, aopt);
    assert(~v2.zero_slope_pass, 'T2: θ_sys=0.01>0.005 应 FAIL');
    assert(v2.theta_fake_rms_max_mrad_observed > 0.005, 'T2: 折算 observed 应 > 门');
    fprintf('  T2 slope 超门(sys):   Nframe RMS=%.4f > 0.005 → FAIL  PASS\n', ...
        v2.theta_fake_rms_max_mrad_observed);

    %% ===== T3: 纯 noise → N_frame 折算翻盘 + chi2≈1 (单 pattern + 多 ray 稳健) =====
    % σ: θ_noise_1f = sens*σ/sqrt(Szz) ≈ 0.009 (1frame >0.005); Nframe 折算 /sqrt(10) ≈ 0.003 (<0.005).
    % 用 1 pattern + 500 ray 压低 sys/noise 分解的抽样噪声, 让折算量稳定 < 0.005.
    sig = 0.009 * sqrt(Szz) / sens;
    recs3 = mk_dataset({'A3'}, z_vec, 500, 'noise', struct('sigma',sig,'sigma_used',sig), 13);
    [v3, d3] = compute_theta_slope_acceptance(recs3, [], cfg, aopt);
    a3n = d3.per_pattern_theta(strcmp({d3.per_pattern_theta.pattern},'A3'));
    c0  = d3.per_cell_chi2(strcmp({d3.per_cell_chi2.pattern},'A3') & [d3.per_cell_chi2.z_mm]==0);
    assert(abs(c0.chi2_red_u - 1) < 0.20, sprintf('T3: chi2_red_u=%.3f 应≈1', c0.chi2_red_u));
    assert(a3n.rms_x_mrad > 0.005, sprintf('T3: 单帧 rms_x=%.4f 应>0.005', a3n.rms_x_mrad));
    assert(a3n.rms_x_nframe_mrad < 0.005, sprintf('T3: Nframe rms_x=%.4f 应<0.005', a3n.rms_x_nframe_mrad));
    assert(a3n.rms_x_nframe_mrad < a3n.rms_x_mrad, 'T3: 折算应减小 RMS');
    % fold 恒等式: rmsNf² = sys² + noise_1f²/Nf
    lhs = a3n.rms_x_nframe_mrad ^ 2;
    rhs = a3n.theta_sys_x_mrad ^ 2 + a3n.theta_noise_1f_x_mrad ^ 2 / Nf;
    assert(abs(lhs - rhs) < 1e-12, 'T3: N_frame fold 恒等式不符');
    assert(v3.zero_slope_pass && v3.chi2_pass && v3.acceptance_pass, 'T3: 折算后应组合 PASS');
    fprintf('  T3 noise+折算翻盘:    1frame=%.4f → Nframe=%.4f (<0.005) chi2=%.2f acceptance  PASS\n', ...
        a3n.rms_x_mrad, a3n.rms_x_nframe_mrad, c0.chi2_red_u);

    %% ===== T4: chi2 超门 (σ_used = σ/2 → chi2_red≈4) =====
    recs4 = mk_dataset(crit, z_vec, 100, 'noise', struct('sigma',sig,'sigma_used',sig/2), 14);
    [v4, d4] = compute_theta_slope_acceptance(recs4, [], cfg, aopt);
    c4 = d4.per_cell_chi2(strcmp({d4.per_cell_chi2.pattern},'A3') & [d4.per_cell_chi2.z_mm]==0);
    assert(abs(c4.chi2_red_u - 4) < 1.0, sprintf('T4: chi2_red_u=%.3f 应≈4', c4.chi2_red_u));
    assert(~v4.chi2_pass && ~v4.acceptance_pass, 'T4: chi2_red≈4>1.5 应 chi2 FAIL → acceptance FAIL');
    fprintf('  T4 chi2 超门:         chi2_red=%.2f → chi2_pass=0 acceptance=0  PASS\n', c4.chi2_red_u);

    %% ===== T5: coverage 非阻塞 =====
    cov_low = mk_cov(crit, [-0.5 0 0.5], 0.30, 0.60);
    v5 = compute_theta_slope_acceptance(recs3, cov_low, cfg, aopt);
    assert(~v5.coverage_aux_pass, 'T5: 低 cov → coverage_aux_pass=false');
    assert(v5.acceptance_pass, 'T5: coverage 非阻塞, acceptance_pass 仍 true');
    fprintf('  T5 coverage 非阻塞:   cov_aux=%d 但 acceptance=%d  PASS\n', ...
        v5.coverage_aux_pass, v5.acceptance_pass);

    %% ===== T6: WLS 加权 (大 σ_used 的 z 被降权) =====
    r6 = [ ...
        mk_rec('A3',-1, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 0, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 1, 1, 10, 0, 1e6, 1) ];
    [~, d6] = compute_theta_slope_acceptance(r6, [], cfg, aopt);
    a3_6 = d6.per_pattern_theta(strcmp({d6.per_pattern_theta.pattern},'A3'));
    assert(a3_6.rms_x_mrad < 0.5, sprintf('T6: 加权 θ=%.4f 应 << 等权 (~12.5)', a3_6.rms_x_mrad));
    fprintf('  T6 WLS 加权:          θ_fake_x(1f)=%.4f (outlier 降权)  PASS\n', a3_6.rms_x_mrad);

    %% ===== T7: 缺 ray_idx → 报错 =====
    r7 = rmfield(mk_rec('A3', 0, 1, 0, 0, 1, 1), 'ray_idx');
    threw = false;
    try, compute_theta_slope_acceptance(r7, [], cfg, aopt); catch, threw = true; end
    assert(threw, 'T7: 缺 ray_idx 应报错');
    fprintf('  T7 缺 ray_idx 报错:   PASS\n');

    %% ===== T8: systematic/noise 分解 =====
    % combo: 已知 sys (θ=0.020) + 已知 noise (θ_noise_1f=0.005). 分解应各自还原.
    k_sys = 0.020 / sens;                       % θ_sys = 0.020 mrad
    sig8  = 0.005 * sqrt(Szz) / sens;           % θ_noise_1f = sens*σ/sqrt(Szz) = 0.005 mrad
    recs8 = mk_dataset(crit, z_vec, 200, 'combo', struct('kx',k_sys,'ky',0,'sigma',sig8), 18);
    [~, d8] = compute_theta_slope_acceptance(recs8, [], cfg, aopt);
    a8 = d8.per_pattern_theta(strcmp({d8.per_pattern_theta.pattern},'A3'));
    assert(abs(a8.theta_sys_x_mrad - 0.020) < 0.003, ...
        sprintf('T8: sys_x=%.4f 应≈0.020', a8.theta_sys_x_mrad));
    assert(abs(a8.theta_noise_1f_x_mrad - 0.005) < 5e-4, ...
        sprintf('T8: noise1f_x=%.5f 应≈0.005 (解析)', a8.theta_noise_1f_x_mrad));
    fprintf('  T8 sys/noise 分解:    sys_x=%.4f (exp .020) noise1f_x=%.5f (exp .005)  PASS\n', ...
        a8.theta_sys_x_mrad, a8.theta_noise_1f_x_mrad);

    fprintf('test_theta_slope_acceptance: PASSED (T1-T8)\n');

end


% =========================================================================
function recs = mk_dataset(pat_list, z_vec, n_rays, mode, p, seed)
% 合成 records: 每 pattern n_rays 条 ray, 每 ray n_z 条 record (z 内层).
%   'sys'   : e=p.kx*z (det), σ_used=p.sigma (取极小 → noise≈0). 纯 systematic.
%   'noise' : e=p.sigma*randn (seeded), σ_used=p.sigma_used. 纯 noise.
%   'combo' : e=p.kx*z + p.sigma*randn, σ_used=p.sigma.
if nargin >= 6 && ~isempty(seed)
    try, rng(seed); catch, rand('seed', seed); randn('seed', seed); end
end
if ~isfield(p,'ky'), p.ky = 0; end
if ~isfield(p,'sigma_used'), p.sigma_used = p.sigma; end
nz = numel(z_vec);  np = numel(pat_list);
total = np * n_rays * nz;
recs = repmat(mk_rec(pat_list{1}, z_vec(1), 1, 0, 0, p.sigma, p.sigma), total, 1);  % 预分配
idx = 0;  ray = 0;
for ip = 1:np
    for r = 1:n_rays
        ray = ray + 1;
        for iz = 1:nz
            z = z_vec(iz);
            switch mode
                case 'sys'
                    eu = p.kx*z;  ev = p.ky*z;  su = p.sigma;       sv = p.sigma;
                case 'noise'
                    eu = p.sigma*randn;  ev = p.sigma*randn;  su = p.sigma_used; sv = p.sigma_used;
                case 'combo'
                    eu = p.kx*z + p.sigma*randn;  ev = p.ky*z + p.sigma*randn;  su = p.sigma; sv = p.sigma;
            end
            idx = idx + 1;
            recs(idx) = mk_rec(pat_list{ip}, z, ray, eu, ev, su, sv);
        end
    end
end
end


function r = mk_rec(pat, z, ray, eu, ev, su, sv)
ut = 100; vt = 100;
r = struct( ...
    'pattern',           pat, ...
    'z_mm',              z, ...
    'ray_idx',           uint32(ray), ...
    'z_idx',             uint32(0), ...
    'success',           true, ...
    'low_observability', false, ...
    'u_true_pix',        ut, ...
    'v_true_pix',        vt, ...
    'u_fit_pix',         ut + eu, ...
    'v_fit_pix',         vt + ev, ...
    'e_u_pix',           eu, ...
    'e_v_pix',           ev, ...
    'sigma_used_u_pix',  su, ...
    'sigma_used_v_pix',  sv, ...
    'sigma_fit_u_pix',   su, ...
    'sigma_fit_v_pix',   sv);
end


function cov = mk_cov(pat_list, z_list, c1, c2)
cov = [];
for ip = 1:numel(pat_list)
    for iz = 1:numel(z_list)
        e = struct('pattern', pat_list{ip}, 'z_mm', z_list(iz), ...
            'coverage_1sigma_u', c1, 'coverage_1sigma_v', c1, ...
            'coverage_2sigma_u', c2, 'coverage_2sigma_v', c2);
        if isempty(cov), cov = e; else, cov(end+1) = e; end %#ok<AGROW>
    end
end
end
