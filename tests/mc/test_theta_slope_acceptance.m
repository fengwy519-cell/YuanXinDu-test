function test_theta_slope_acceptance(test_output_dir_base)
% test_theta_slope_acceptance  (Task 5E Step B) compute_theta_slope_acceptance 单测
%
% 用合成 records (已知斜率 / 已知 chi2 比值) 验公式与判定逻辑, 不跑真实 fit (<5s).
%
%   T1  slope 恢复: 注入精确斜率 k → θ_fake = sens·k (=p_um_per_pix·k), zero_slope_pass
%   T2  slope 超门: θ_fake > 0.005 → zero_slope_pass=false
%   T3  chi2 自洽 + 组合 PASS: e=σ (chi2_red=1) + slope=0 → acceptance_pass=true
%   T4  chi2 超门: e=2σ → chi2_red=4 → chi2_pass=false → acceptance_pass=false
%   T5  coverage 非阻塞: 组合 PASS + 低 cov → coverage_aux_pass=false 但 acceptance_pass=true
%   T6  WLS 加权: 大 σ_used 的 z 点被降权 (不被 outlier 主导)
%   T7  缺 ray_idx → 报错 (老 records 不支持)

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
    sens = cfg.p_um_per_pix;             % 2.5 um/pix
    z_vec = [-1.5, -0.5, 0, 0.5, 1.5];
    crit = {'A3','A4','B3'};

    %% ===== T1: slope 恢复 → θ_fake = sens·k =====
    k0 = 0.0012;                          % pix/mm → θ = 2.5*0.0012 = 0.003 mrad (< 0.005)
    recs = mk_dataset(crit, z_vec, 10, k0, 0, 'slope', cfg);
    [v1, d1] = compute_theta_slope_acceptance(recs, [], cfg);
    a3 = d1.per_pattern_theta(strcmp({d1.per_pattern_theta.pattern},'A3'));
    assert(abs(a3.rms_x_mrad - sens*k0) < 1e-6, ...
        sprintf('T1: rms_x=%.6f expected %.6f', a3.rms_x_mrad, sens*k0));
    assert(a3.rms_y_mrad < 1e-9, 'T1: k_y=0 → rms_y≈0');
    assert(v1.zero_slope_pass, 'T1: θ_fake=0.003<0.005 应 zero_slope_pass');
    fprintf('  T1 slope 恢复:        θ_fake_x=%.4f mrad (=sens·k) zero_slope_pass  PASS\n', a3.rms_x_mrad);

    %% ===== T2: slope 超门 =====
    k_big = 0.004;                        % θ = 0.010 mrad > 0.005
    recs2 = mk_dataset(crit, z_vec, 10, k_big, 0, 'slope', cfg);
    v2 = compute_theta_slope_acceptance(recs2, [], cfg);
    assert(~v2.zero_slope_pass, 'T2: θ_fake=0.01>0.005 应 zero_slope FAIL');
    assert(v2.theta_fake_rms_max_mrad_observed > 0.005, 'T2: observed RMS 应 > 门');
    fprintf('  T2 slope 超门:        worst RMS|θ_fake|=%.4f > 0.005 → FAIL  PASS\n', ...
        v2.theta_fake_rms_max_mrad_observed);

    %% ===== T3: chi2=1 + slope=0 → 组合 PASS =====
    % e = σ (常量) → r=1 → chi2_red=1; u_fit 常量 → slope=0
    recs3 = mk_dataset(crit, z_vec, 10, 0, 0, 'chi2_unit', cfg);
    [v3, d3] = compute_theta_slope_acceptance(recs3, [], cfg);
    c0 = d3.per_cell_chi2(strcmp({d3.per_cell_chi2.pattern},'A3') & [d3.per_cell_chi2.z_mm]==0);
    assert(abs(c0.chi2_red_u - 1) < 1e-9, sprintf('T3: chi2_red_u=%.6f expected 1', c0.chi2_red_u));
    assert(v3.zero_slope_pass && v3.chi2_pass, 'T3: 应 zero_slope & chi2 都过');
    assert(v3.acceptance_pass, 'T3: 组合应 acceptance_pass');
    fprintf('  T3 chi2=1 组合 PASS:  chi2_red=%.3f acceptance_pass=%d  PASS\n', ...
        c0.chi2_red_u, v3.acceptance_pass);

    %% ===== T4: chi2 超门 (e=2σ → chi2_red=4) =====
    recs4 = mk_dataset(crit, z_vec, 10, 0, 0, 'chi2_4x', cfg);
    [v4, d4] = compute_theta_slope_acceptance(recs4, [], cfg);
    c4 = d4.per_cell_chi2(strcmp({d4.per_cell_chi2.pattern},'A3') & [d4.per_cell_chi2.z_mm]==0);
    assert(abs(c4.chi2_red_u - 4) < 1e-9, sprintf('T4: chi2_red_u=%.6f expected 4', c4.chi2_red_u));
    assert(~v4.chi2_pass, 'T4: chi2_red=4>1.5 应 chi2 FAIL');
    assert(~v4.acceptance_pass, 'T4: chi2 FAIL → acceptance_pass=false');
    fprintf('  T4 chi2 超门:         chi2_red=%.1f → chi2_pass=0 acceptance=0  PASS\n', c4.chi2_red_u);

    %% ===== T5: coverage 非阻塞 =====
    % 组合 PASS 的 records (e=σ, slope=0) + 故意低 cov 的 coverage_post
    cov_low = mk_cov(crit, [-0.5 0 0.5], 0.30, 0.60);   % cov 远低于辅助门 0.50/0.85
    [v5, ~] = compute_theta_slope_acceptance(recs3, cov_low, cfg);
    assert(~v5.coverage_aux_pass, 'T5: 低 cov → coverage_aux_pass=false');
    assert(v5.acceptance_pass, 'T5: coverage 非阻塞, acceptance_pass 仍应 true');
    fprintf('  T5 coverage 非阻塞:   cov_aux_pass=%d 但 acceptance_pass=%d  PASS\n', ...
        v5.coverage_aux_pass, v5.acceptance_pass);

    %% ===== T6: WLS 加权 (大 σ 的 z 被降权) =====
    % 单 ray, z=[-1 0 1], e_u=[0 0 10] 但 z=1 的 σ_used=1e6 (降权).
    % 加权斜率应 ≈ 0 (被 [-1,0] 两点主导); 等权斜率会被 +10 outlier 拉大.
    r6 = [ ...
        mk_rec('A3',-1, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 0, 1, 0,  0, 1,   1); ...
        mk_rec('A3', 1, 1, 10, 0, 1e6, 1) ];
    [~, d6] = compute_theta_slope_acceptance(r6, [], cfg);
    a3_6 = d6.per_pattern_theta(strcmp({d6.per_pattern_theta.pattern},'A3'));
    % 等权斜率会给 θ ~ sens*(10/2)=12.5 mrad; 加权后应 << 1 mrad
    assert(a3_6.rms_x_mrad < 0.5, ...
        sprintf('T6: 加权斜率 θ=%.4f 应 << 等权值 (~12.5)', a3_6.rms_x_mrad));
    fprintf('  T6 WLS 加权:          θ_fake_x=%.4f mrad (outlier 被降权)  PASS\n', a3_6.rms_x_mrad);

    %% ===== T7: 缺 ray_idx → 报错 =====
    r7 = rmfield(mk_rec('A3', 0, 1, 0, 0, 1, 1), 'ray_idx');
    threw = false;
    try, compute_theta_slope_acceptance(r7, [], cfg); catch, threw = true; end
    assert(threw, 'T7: 缺 ray_idx 应报错');
    fprintf('  T7 缺 ray_idx 报错:   PASS\n');

    fprintf('test_theta_slope_acceptance: PASSED (T1-T7)\n');

end


% =========================================================================
function recs = mk_dataset(pat_list, z_vec, n_rays, k_x, k_y, mode, cfg) %#ok<INUSD>
% 构合成 records: 每 pattern n_rays 条 ray, 每 ray n_z 条 record (z 内层).
% mode:
%   'slope'      e_u=k_x*z, e_v=k_y*z (精确斜率, 无噪声); σ_used=1
%   'chi2_unit'  e_u=σ, e_v=σ (常量 → r=1 → chi2_red=1; slope=0); σ_used=1
%   'chi2_4x'    e_u=2σ, e_v=2σ (→ chi2_red=4)
su = 1; sv = 1;
recs = [];
ray = 0;
for ip = 1:numel(pat_list)
    for r = 1:n_rays
        ray = ray + 1;
        for iz = 1:numel(z_vec)
            z = z_vec(iz);
            switch mode
                case 'slope',     eu = k_x*z;  ev = k_y*z;
                case 'chi2_unit', eu = su;     ev = sv;
                case 'chi2_4x',   eu = 2*su;   ev = 2*sv;
            end
            rec = mk_rec(pat_list{ip}, z, ray, eu, ev, su, sv);
            if isempty(recs), recs = rec; else, recs(end+1) = rec; end %#ok<AGROW>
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
% 合成 coverage_post (仅含 compute_theta_slope_acceptance 辅助门用到的字段)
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
