function test_theta_slope_acceptance(test_output_dir_base)
% test_theta_slope_acceptance  (Task 5E 数学家重构) compute_theta_slope_acceptance 单测
%
% 合成 records 验新判据 (无偏 bias_θ + θ 层传播一致性 κ_θ; chi2 降 AUX). 不跑真实 fit.
%
%   T1  无偏 + κ_θ≈1 (纯 noise, 多帧): bias≈0, u_alg≈U_wp → κ_θ≈1 → acceptance PASS
%   T2  无偏 FAIL: 所有 ray 同一确定性斜率 (净 bias) → |bias_θ|>门 → unbiased FAIL
%   T3  κ_θ FAIL: per-ray 随机系统斜率 (跨相位 systematic) + 小帧噪声 → κ_θ≫1 → FAIL
%   T4  chi2 非阻塞: σ_used=σ/2 (chi2_red≈4) 但 bias≈0/κ_θ≈1 → acceptance 仍 PASS
%   T5  coverage 非阻塞: PASS 数据 + 低 cov → acceptance 仍 PASS
%   T6  WLS 加权: 大 σ_used 的 z 点被降权 (θ_fake 不被 outlier 主导)
%   T7  缺 ray_idx → 报错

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
    sens = cfg.p_um_per_pix;
    z_vec = [-1.5, -0.5, 0, 0.5, 1.5];
    Szz = sum((z_vec - mean(z_vec)) .^ 2);
    crit = {'A3','A4','B3'};

    %% ===== T1: 无偏 + κ_θ≈1 (纯 noise, 10 帧) =====
    sig = 0.01;
    recs = mk_dataset({'A3'}, z_vec, 100, 10, 'noise', struct('sigma',sig,'sigma_used',sig), 11);
    [v1, d1] = compute_theta_slope_acceptance(recs, [], cfg);
    a3 = d1.per_pattern_theta(strcmp({d1.per_pattern_theta.pattern},'A3'));
    assert(abs(a3.bias_x_mrad) < v1.bias_gate_mrad, sprintf('T1: bias_x=%.4f 应<门', a3.bias_x_mrad));
    assert(a3.kappa_theta_x > 0.7 && a3.kappa_theta_x < 1.4, ...
        sprintf('T1: κ_θ_x=%.2f 应≈1 (纯 noise 传播一致)', a3.kappa_theta_x));
    assert(v1.unbiased_pass && v1.kappa_theta_pass && v1.acceptance_pass, 'T1: 应 PASS');
    fprintf('  T1 无偏+κ_θ≈1:        bias_x=%+.4f κ_θ_x=%.2f u_alg_x=%.4f → PASS  PASS\n', ...
        a3.bias_x_mrad, a3.kappa_theta_x, a3.u_alg_x_mrad);

    %% ===== T2: 无偏 FAIL (所有 ray 同一确定性斜率 → 净 bias) =====
    kc = 0.010 / sens;     % bias_θ = sens·kc = 0.010 > 门(0.2·0.025=0.005)
    recs2 = mk_dataset({'A3'}, z_vec, 30, 4, 'sys_common', struct('kx',kc,'sigma',1e-4), 12);
    v2 = compute_theta_slope_acceptance(recs2, [], cfg);
    assert(~v2.unbiased_pass && ~v2.acceptance_pass, 'T2: 净 bias → unbiased FAIL');
    assert(v2.worst_abs_bias_mrad > v2.bias_gate_mrad, 'T2: worst bias 应>门');
    fprintf('  T2 无偏 FAIL:         worst|bias|=%.4f > %.4f → FAIL  PASS\n', ...
        v2.worst_abs_bias_mrad, v2.bias_gate_mrad);

    %% ===== T3: κ_θ FAIL (跨相位 systematic 斜率) =====
    % 每 ray 随机系统斜率 k_ray~N(0,k_sys_std) (帧间固定) + 小帧噪声 σ_n.
    % u_alg≈sens·k_sys_std (跨相位), U_wp≈σ_n 传播 (within-phase) → κ_θ≫1.
    k_sys_std = 0.020 / sens;   % systematic θ 散布 ≈ 0.020
    sig_n = 0.009;              % 小帧噪声 → U_wp ≈ 0.003
    recs3 = mk_dataset({'A3'}, z_vec, 100, 10, 'sys_phase', ...
        struct('k_sys_std',k_sys_std,'sigma_n',sig_n), 13);
    [v3, d3] = compute_theta_slope_acceptance(recs3, [], cfg);
    a3s = d3.per_pattern_theta(strcmp({d3.per_pattern_theta.pattern},'A3'));
    assert(a3s.kappa_theta_x > v3.kappa_theta_max, ...
        sprintf('T3: κ_θ_x=%.2f 应>门%.1f (systematic 主导)', a3s.kappa_theta_x, v3.kappa_theta_max));
    assert(~v3.kappa_theta_pass && ~v3.acceptance_pass, 'T3: κ_θ 超门 → FAIL');
    fprintf('  T3 κ_θ FAIL:          κ_θ_x=%.1f u_alg=%.4f U_wp=%.4f → FAIL  PASS\n', ...
        a3s.kappa_theta_x, a3s.u_alg_x_mrad, a3s.U_wp_x_mrad);

    %% ===== T4: chi2 非阻塞 (σ_used=σ/2 → chi2≈4 但 acceptance 不受影响) =====
    recs4 = mk_dataset(crit, z_vec, 40, 10, 'noise', struct('sigma',sig,'sigma_used',sig/2), 14);
    [v4, d4] = compute_theta_slope_acceptance(recs4, [], cfg);
    c4 = d4.per_cell_chi2(strcmp({d4.per_cell_chi2.pattern},'A3') & [d4.per_cell_chi2.z_mm]==0);
    assert(abs(c4.chi2_red_u - 4) < 1.0, sprintf('T4: chi2_red=%.2f 应≈4', c4.chi2_red_u));
    assert(~v4.chi2_sanity_pass, 'T4: chi2_sanity 应 FAIL');
    assert(v4.acceptance_pass, 'T4: chi2 非阻塞, acceptance 仍 PASS');
    fprintf('  T4 chi2 非阻塞:       chi2_red=%.2f (sanity FAIL) 但 acceptance=%d  PASS\n', ...
        c4.chi2_red_u, v4.acceptance_pass);

    %% ===== T5: coverage 非阻塞 =====
    cov_low = mk_cov(crit, [-0.5 0 0.5], 0.30, 0.60);
    v5 = compute_theta_slope_acceptance(recs, cov_low, cfg);
    assert(~v5.coverage_aux_pass && v5.acceptance_pass, 'T5: coverage 非阻塞');
    fprintf('  T5 coverage 非阻塞:   cov_aux=%d acceptance=%d  PASS\n', ...
        v5.coverage_aux_pass, v5.acceptance_pass);

    %% ===== T6: WLS 加权 (大 σ_used 的 z 被降权) =====
    % 单 ray, 1 帧: z=[-1,0,1], e_u=[0,0,10] 但 z=1 σ_used=1e6 → 加权斜率≈0.
    r6 = [ ...
        mk_rec('A3',-1, 1, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 0, 1, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 1, 1, 1, 10, 0, 1e6, 1) ];
    [~, d6] = compute_theta_slope_acceptance(r6, [], cfg);
    a3_6 = d6.per_pattern_theta(strcmp({d6.per_pattern_theta.pattern},'A3'));
    assert(abs(a3_6.bias_x_mrad) < 0.5, sprintf('T6: 加权 θ=%.4f 应<<等权(~12.5)', a3_6.bias_x_mrad));
    fprintf('  T6 WLS 加权:          θ_fake_x=%.4f (outlier 降权)  PASS\n', a3_6.bias_x_mrad);

    %% ===== T7: 缺 ray_idx → 报错 =====
    r7 = rmfield(mk_rec('A3', 0, 1, 1, 0, 0, 1, 1), 'ray_idx');
    threw = false;
    try, compute_theta_slope_acceptance(r7, [], cfg); catch, threw = true; end
    assert(threw, 'T7: 缺 ray_idx 应报错');
    fprintf('  T7 缺 ray_idx 报错:   PASS\n');

    %% ===== T8: E5 回归 — z-变噪声 + 失配 flat σ_used → 纯噪声 κ_θ 仍≈1 =====
    % 真噪声 sigma_n U形(边缘 0.04, 中心 0.004), σ_used 记成 flat 0.01.
    % 老码(斜率用 σ_used flat=OLS, U_wp 用 umu∝sigma_n=GLS): κ_θ≈2 假象;
    % 修复(斜率/U_wp 同用 1/umu²): κ_θ≈1. 这是单测能暴露 E5 的关键用例 (T1 因 z-无关 σ 不能).
    sn_vec = [0.04, 0.008, 0.004, 0.008, 0.04];   % U形, 对称, 边缘=10×中心
    recs8 = mk_dataset({'A4'}, z_vec, 150, 10, 'noise_zvar', ...
        struct('sigma_n_vec', sn_vec, 'sigma_used', 0.01), 18);
    [v8, d8] = compute_theta_slope_acceptance(recs8, [], cfg);
    a4 = d8.per_pattern_theta(strcmp({d8.per_pattern_theta.pattern},'A4'));
    assert(abs(a4.bias_x_mrad) < v8.bias_gate_mrad, ...
        sprintf('T8: 纯噪声 bias_x=%.4f 应<门 %.4f', a4.bias_x_mrad, v8.bias_gate_mrad));
    assert(a4.kappa_theta_x > 0.7 && a4.kappa_theta_x < 1.5, ...
        sprintf('T8: κ_θ_x=%.2f 应≈1 (E5 修复后; 老码权重失配会给~2)', a4.kappa_theta_x));
    fprintf('  T8 E5回归(z变噪声):   κ_θ_x=%.2f (失配flat σ_used 下仍≈1; T1 测不到此项)  PASS\n', ...
        a4.kappa_theta_x);

    fprintf('test_theta_slope_acceptance: PASSED (T1-T8)\n');

end


% =========================================================================
function recs = mk_dataset(pat_list, z_vec, n_rays, n_frames, mode, p, seed)
% pattern → ray(phase) → z → frame. 每 (ray,z) n_frames 帧.
%   'noise'      : e=p.sigma*randn (每帧独立), σ_used=p.sigma_used. 零系统.
%   'sys_common' : e=p.kx*z (所有 ray/帧同一确定性斜率) + 微噪 → 净 bias.
%   'sys_phase'  : per-ray k_ray~N(0,p.k_sys_std) (帧间固定) + p.sigma_n*randn 帧噪;
%                  σ_used=p.sigma_n. 跨相位 systematic 斜率散布.
if nargin >= 7 && ~isempty(seed)
    try, rng(seed); catch, end
end
nz = numel(z_vec);  np = numel(pat_list);
total = np * n_rays * nz * n_frames;
recs = repmat(mk_rec(pat_list{1}, z_vec(1), 1, 1, 0, 0, 1, 1), total, 1);
idx = 0;  ray = 0;
for ip = 1:np
    for r = 1:n_rays
        ray = ray + 1;
        if strcmp(mode, 'sys_phase'), k_ray = p.k_sys_std * randn; end
        for iz = 1:nz
            z = z_vec(iz);
            for iff = 1:n_frames
                switch mode
                    case 'noise'
                        eu = p.sigma*randn;  ev = p.sigma*randn;  su = p.sigma_used; sv = p.sigma_used;
                    case 'sys_common'
                        eu = p.kx*z + p.sigma*randn;  ev = p.sigma*randn;  su = max(p.sigma,1e-6); sv = su;
                    case 'sys_phase'
                        eu = k_ray*z + p.sigma_n*randn;  ev = p.sigma_n*randn;  su = p.sigma_n; sv = p.sigma_n;
                    case 'noise_zvar'
                        % E5 回归: 真噪声 sigma_n 随 z 变(U形), σ_used 记成 flat → 帧散布
                        % umu∝sigma_n(z) 与 σ_used flat 的 z-形状不同 (暴露权重失配).
                        sn = p.sigma_n_vec(iz);
                        eu = sn*randn;  ev = sn*randn;  su = p.sigma_used;  sv = p.sigma_used;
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
    'pattern', pat, 'z_mm', z, 'ray_idx', uint32(ray), 'z_idx', uint32(0), ...
    'frame_idx', uint32(frame), 'success', true, 'low_observability', false, ...
    'u_true_pix', ut, 'v_true_pix', vt, 'u_fit_pix', ut+eu, 'v_fit_pix', vt+ev, ...
    'e_u_pix', eu, 'e_v_pix', ev, 'sigma_used_u_pix', su, 'sigma_used_v_pix', sv, ...
    'sigma_fit_u_pix', su, 'sigma_fit_v_pix', sv);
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
