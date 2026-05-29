function test_theta_slope_acceptance(test_output_dir_base)
% test_theta_slope_acceptance  (Task 5E) compute_theta_slope_acceptance 单测
%
% 合成 records (σ_used 与实际散布一致) 验公式与判定. 不跑真实 fit (<5s).
% 多帧 MC 后: zero-slope 按 (ray,z) 帧平均 → per-z 质心 → 拟斜率 → 交付物 θ_fake
% (直接测量, 无 σ 代理). gate 用帧平均 rmsNf; 兼报单帧 rms1f.
%
%   T1  slope 恢复 (sys, 单帧): 注入精确斜率 k → θ_fake=sens·k; 单帧==帧平均 (1 帧);
%       θ=0.003<0.005 → zero_slope_pass
%   T2  slope 超门 (sys): θ=0.010 → rmsNf>0.005 → zero_slope_pass=false
%   T3  帧平均降噪翻盘 + chi2: 10 帧纯 noise → rmsNf≈rms1f/√10; 1frame>0.005 但
%       帧平均<0.005 → 翻 PASS; chi2_red≈1; acceptance_pass=true
%   T4  chi2 超门: σ_used=σ/2 → chi2_red≈4 → chi2_pass=false
%   T5  coverage 非阻塞: T3 式 PASS + 低 cov → coverage_aux_pass=false 但 acceptance=true
%   T6  WLS 加权: 大 σ_used 的 z 点被降权
%   T7  缺 ray_idx → 报错
%   T8  帧平均比值: n_frames 帧纯 noise → rmsNf ≈ rms1f / sqrt(n_frames)

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end

    cfg  = cfg_default();
    sens = cfg.p_um_per_pix;               % 2.5 um/pix
    z_vec = [-1.5, -0.5, 0, 0.5, 1.5];
    Szz = sum((z_vec - mean(z_vec)) .^ 2);  % = 5
    crit = {'A3','A4','B3'};

    %% ===== T1: slope 恢复 (sys, 单帧) =====
    k0 = 0.003 / sens;                      % θ = sens*k0 = 0.003 mrad (<0.005)
    recs = mk_dataset(crit, z_vec, 20, 1, 'sys', struct('kx',k0,'ky',0,'sigma',1e-6), 11);
    [v1, d1] = compute_theta_slope_acceptance(recs, [], cfg);
    a3 = d1.per_pattern_theta(strcmp({d1.per_pattern_theta.pattern},'A3'));
    assert(abs(a3.rms_x_mrad - 0.003) < 1e-5, sprintf('T1: rms1f_x=%.6f exp 0.003', a3.rms_x_mrad));
    assert(abs(a3.rms_x_nframe_mrad - a3.rms_x_mrad) < 1e-9, 'T1: 1 帧 → 帧平均==单帧');
    assert(a3.n_frames == 1, 'T1: n_frames=1');
    assert(v1.zero_slope_pass, 'T1: 0.003<0.005 应 zero_slope_pass');
    fprintf('  T1 slope 恢复(sys):   θ_fake_x=%.4f (单帧==帧平均) zero_slope_pass  PASS\n', a3.rms_x_mrad);

    %% ===== T2: slope 超门 =====
    k_big = 0.010 / sens;
    recs2 = mk_dataset(crit, z_vec, 20, 1, 'sys', struct('kx',k_big,'ky',0,'sigma',1e-6), 12);
    v2 = compute_theta_slope_acceptance(recs2, [], cfg);
    assert(~v2.zero_slope_pass, 'T2: θ=0.01>0.005 应 FAIL');
    assert(v2.theta_fake_rms_max_mrad_observed > 0.005, 'T2: observed 应 >门');
    fprintf('  T2 slope 超门:        RMS=%.4f > 0.005 → FAIL  PASS\n', v2.theta_fake_rms_max_mrad_observed);

    %% ===== T3: 帧平均降噪翻盘 + chi2≈1 (10 帧纯 noise) =====
    % σ: rms1f = sens*σ/sqrt(Szz) ≈ 0.011 (>0.005); 帧平均 /sqrt(10) ≈ 0.0035 (<0.005).
    sig = 0.011 * sqrt(Szz) / sens;
    recs3 = mk_dataset({'A3'}, z_vec, 100, 10, 'noise', struct('sigma',sig,'sigma_used',sig), 13);
    [v3, d3] = compute_theta_slope_acceptance(recs3, [], cfg);
    a3n = d3.per_pattern_theta(strcmp({d3.per_pattern_theta.pattern},'A3'));
    c0  = d3.per_cell_chi2(strcmp({d3.per_cell_chi2.pattern},'A3') & [d3.per_cell_chi2.z_mm]==0);
    assert(a3n.n_frames == 10, sprintf('T3: n_frames=%d exp 10', a3n.n_frames));
    assert(abs(c0.chi2_red_u - 1) < 0.20, sprintf('T3: chi2_red_u=%.3f 应≈1', c0.chi2_red_u));
    assert(a3n.rms_x_mrad > 0.005, sprintf('T3: 单帧 rms_x=%.4f 应>0.005', a3n.rms_x_mrad));
    assert(a3n.rms_x_nframe_mrad < 0.005, sprintf('T3: 帧平均 rms_x=%.4f 应<0.005', a3n.rms_x_nframe_mrad));
    assert(a3n.rms_x_nframe_mrad < a3n.rms_x_mrad, 'T3: 帧平均应降噪');
    assert(v3.zero_slope_pass && v3.chi2_pass && v3.acceptance_pass, 'T3: 帧平均后组合 PASS');
    fprintf('  T3 帧平均翻盘:        单帧=%.4f → 帧平均=%.4f (<0.005) chi2=%.2f acceptance  PASS\n', ...
        a3n.rms_x_mrad, a3n.rms_x_nframe_mrad, c0.chi2_red_u);

    %% ===== T4: chi2 超门 =====
    recs4 = mk_dataset(crit, z_vec, 40, 10, 'noise', struct('sigma',sig,'sigma_used',sig/2), 14);
    [v4, d4] = compute_theta_slope_acceptance(recs4, [], cfg);
    c4 = d4.per_cell_chi2(strcmp({d4.per_cell_chi2.pattern},'A3') & [d4.per_cell_chi2.z_mm]==0);
    assert(abs(c4.chi2_red_u - 4) < 1.0, sprintf('T4: chi2_red_u=%.3f 应≈4', c4.chi2_red_u));
    assert(~v4.chi2_pass && ~v4.acceptance_pass, 'T4: chi2≈4>1.5 → chi2 FAIL → acceptance FAIL');
    fprintf('  T4 chi2 超门:         chi2_red=%.2f → chi2_pass=0 acceptance=0  PASS\n', c4.chi2_red_u);

    %% ===== T5: coverage 非阻塞 =====
    cov_low = mk_cov(crit, [-0.5 0 0.5], 0.30, 0.60);
    v5 = compute_theta_slope_acceptance(recs3, cov_low, cfg);
    assert(~v5.coverage_aux_pass, 'T5: 低 cov → coverage_aux_pass=false');
    assert(v5.acceptance_pass, 'T5: coverage 非阻塞, acceptance 仍 true');
    fprintf('  T5 coverage 非阻塞:   cov_aux=%d 但 acceptance=%d  PASS\n', ...
        v5.coverage_aux_pass, v5.acceptance_pass);

    %% ===== T6: WLS 加权 (大 σ_used 的 z 被降权) =====
    r6 = [ ...
        mk_rec('A3',-1, 1, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 0, 1, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 1, 1, 1, 10, 0, 1e6, 1) ];
    [~, d6] = compute_theta_slope_acceptance(r6, [], cfg);
    a3_6 = d6.per_pattern_theta(strcmp({d6.per_pattern_theta.pattern},'A3'));
    assert(a3_6.rms_x_nframe_mrad < 0.5, sprintf('T6: 加权 θ=%.4f 应 << 等权 (~12.5)', a3_6.rms_x_nframe_mrad));
    fprintf('  T6 WLS 加权:          θ_fake_x=%.4f (outlier 降权)  PASS\n', a3_6.rms_x_nframe_mrad);

    %% ===== T7: 缺 ray_idx → 报错 =====
    r7 = rmfield(mk_rec('A3', 0, 1, 1, 0, 0, 1, 1), 'ray_idx');
    threw = false;
    try, compute_theta_slope_acceptance(r7, [], cfg); catch, threw = true; end
    assert(threw, 'T7: 缺 ray_idx 应报错');
    fprintf('  T7 缺 ray_idx 报错:   PASS\n');

    %% ===== T8: 帧平均比值 rmsNf ≈ rms1f / sqrt(n_frames) =====
    nf8 = 16;                                % 干净比值: /sqrt(16)=/4
    sig8 = 0.012 * sqrt(Szz) / sens;
    recs8 = mk_dataset({'A4'}, z_vec, 150, nf8, 'noise', struct('sigma',sig8,'sigma_used',sig8), 18);
    [~, d8] = compute_theta_slope_acceptance(recs8, [], cfg);
    a8 = d8.per_pattern_theta(strcmp({d8.per_pattern_theta.pattern},'A4'));
    ratio = a8.rms_x_nframe_mrad / a8.rms_x_mrad;
    assert(abs(ratio - 1/sqrt(nf8)) < 0.10, ...
        sprintf('T8: rmsNf/rms1f=%.3f 应≈1/sqrt(%d)=%.3f', ratio, nf8, 1/sqrt(nf8)));
    fprintf('  T8 帧平均比值:        rmsNf/rms1f=%.3f ≈ 1/√%d=%.3f  PASS\n', ratio, nf8, 1/sqrt(nf8));

    fprintf('test_theta_slope_acceptance: PASSED (T1-T8)\n');

end


% =========================================================================
function recs = mk_dataset(pat_list, z_vec, n_rays, n_frames, mode, p, seed)
% 合成 records: pattern → ray(phase) → z → frame. 每 (ray,z) n_frames 帧.
%   'sys'   : e=p.kx*z (所有帧相同 det), σ_used=p.sigma (极小 → 噪声≈0). 纯 systematic.
%   'noise' : e=p.sigma*randn (每帧独立), σ_used=p.sigma_used. 纯 noise.
%   'combo' : e=p.kx*z + p.sigma*randn, σ_used=p.sigma.
if nargin >= 7 && ~isempty(seed)
    try, rng(seed); catch, end
end
if ~isfield(p,'ky'), p.ky = 0; end
if ~isfield(p,'sigma_used'), p.sigma_used = p.sigma; end
nz = numel(z_vec);  np = numel(pat_list);
total = np * n_rays * nz * n_frames;
recs = repmat(mk_rec(pat_list{1}, z_vec(1), 1, 1, 0, 0, p.sigma, p.sigma), total, 1);  % 预分配
idx = 0;  ray = 0;
for ip = 1:np
    for r = 1:n_rays
        ray = ray + 1;
        for iz = 1:nz
            z = z_vec(iz);
            for iff = 1:n_frames
                switch mode
                    case 'sys'
                        eu = p.kx*z;  ev = p.ky*z;  su = p.sigma;       sv = p.sigma;
                    case 'noise'
                        eu = p.sigma*randn;  ev = p.sigma*randn;  su = p.sigma_used; sv = p.sigma_used;
                    case 'combo'
                        eu = p.kx*z + p.sigma*randn;  ev = p.ky*z + p.sigma*randn;  su = p.sigma; sv = p.sigma;
                end
                idx = idx + 1;
                recs(idx) = mk_rec(pat_list{ip}, z, ray, iff, eu, ev, su, sv);
            end
        end
    end
end
end


function r = mk_rec(pat, z, ray, frame, eu, ev, su, sv)
ut = 100; vt = 100;
r = struct( ...
    'pattern',           pat, ...
    'z_mm',              z, ...
    'ray_idx',           uint32(ray), ...
    'z_idx',             uint32(0), ...
    'frame_idx',         uint32(frame), ...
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
