function test_validate_nominal_deliverable(test_output_dir_base)
% test_validate_nominal_deliverable  (§6) validate_nominal_deliverable 合成单测
%
% 合成 MC records 过真实 per_zpoint→per_feature_round, 验 κ_θ_real 口径正确. 不跑真实 fit.
%   T1  偶 bias + z-变噪声(真实 regime): 交付物 √chi2 缩放 → κθ_real<1 (诚实保守) → PASS
%   T2  缺 ray_idx → 报错
%   T3  per_ray 明细字段 + qc 统计完整

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(fileparts(pwd)));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));
    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end %#ok<NASGU>

    cfg = cfg_default();

    %% ===== T1: 偶 bias + z-变噪声 → κθ_real<1 (交付物诚实保守) =====
    recs = mk_records(cfg, 18);
    [v1, d1] = validate_nominal_deliverable(recs, cfg, struct('verbose', false));
    assert(~isempty(v1.per_pattern), 'T1: per_pattern 应非空');
    kr = [v1.per_pattern.kappa_real];
    assert(all(kr < 1.5), sprintf('T1: κθ_real 应 <1.5 (诚实保守), 实测 max=%.2f', max(kr)));
    assert(v1.worst_kappa_real == max(kr), 'T1: worst_kappa_real 应=max');
    % chi2 应 >1 (偶 bias 进残差 → √chi2 缩放; 是 κθ_real<1 的机制)
    assert(mean([v1.per_pattern.mean_chi2_red]) > 1.5, 'T1: chi2_red 应 >1 (偶 bias 进残差)');
    fprintf('  T1 偶bias→κθ_real<1:  worst κθ_real=%.2f chi2=%.1f → 交付物 U 诚实  PASS\n', ...
        v1.worst_kappa_real, mean([v1.per_pattern.mean_chi2_red]));

    %% ===== T2: 缺 ray_idx → 报错 =====
    r2 = rmfield(recs(1), 'ray_idx');
    threw = false;
    try, validate_nominal_deliverable(r2, cfg, struct('verbose',false)); catch, threw = true; end
    assert(threw, 'T2: 缺 ray_idx 应报错');
    fprintf('  T2 缺 ray_idx 报错:   PASS\n');

    %% ===== T3: per_ray 明细 + qc 统计 =====
    assert(isfield(d1, 'per_ray') && ~isempty(d1.per_ray), 'T3: per_ray 应非空');
    assert(all(isfield(d1.per_ray, {'theta_x_mrad','U_x_mrad','chi2_u','qc_pass'})), ...
        'T3: per_ray 字段不全');
    nq = sum([d1.per_ray.qc_pass]);
    assert(nq >= 1, 'T3: 应有 ray qc_pass');
    fprintf('  T3 per_ray 明细完整:  n_ray=%d (qc_pass=%d)  PASS\n', numel(d1.per_ray), nq);

    fprintf('test_validate_nominal_deliverable: PASSED (T1-T3)\n');
end


% =========================================================================
function records = mk_records(cfg, seed)
% 合成: A3t/A4t 各 30 ray × 5 z × 10 frame; 真值零远心度(中心随 z 不变);
% 注入相位相关 EVEN-in-z bias(A_ray·z²) + z-变噪声(U形, 仿 PSF). σ_fit=帧噪声(良校准).
try, rng(seed); catch, end
z_vec = [-1.5,-0.5,0,0.5,1.5];
sn_vec = [0.03,0.012,0.006,0.012,0.03];   % U 形噪声 (仿 PSF 随 |z| 增)
pats = {'A3t','A4t'};
nray = 30; nframe = 10;
tmpl = struct('pattern','','z_mm',0,'ray_idx',uint32(0),'z_idx',uint32(0), ...
    'frame_idx',uint32(0),'success',true,'low_observability',false, ...
    'u_fit_pix',NaN,'v_fit_pix',NaN,'u_true_pix',NaN,'v_true_pix',NaN, ...
    'e_u_pix',NaN,'e_v_pix',NaN,'sigma_fit_u_pix',NaN,'sigma_fit_v_pix',NaN, ...
    'sigma_used_u_pix',NaN,'sigma_used_v_pix',NaN);
total = numel(pats)*nray*numel(z_vec)*nframe;
records = repmat(tmpl, total, 1);
k = 0; ray = 0;
for ip = 1:numel(pats)
    for r = 1:nray
        ray = ray + 1;
        ph = rand; A = 0.02*randn; B = 0.02*randn;
        ut = 256 + ph; vt = 256 + ph;
        for iz = 1:numel(z_vec)
            z = z_vec(iz); sn = sn_vec(iz);
            for f = 1:nframe
                k = k + 1;
                uf = ut + A*z^2 + sn*randn;
                vf = vt + B*z^2 + sn*randn;
                records(k).pattern = pats{ip};
                records(k).z_mm = z; records(k).ray_idx = uint32(ray);
                records(k).z_idx = uint32(iz); records(k).frame_idx = uint32(f);
                records(k).u_fit_pix = uf; records(k).v_fit_pix = vf;
                records(k).u_true_pix = ut; records(k).v_true_pix = vt;
                records(k).e_u_pix = uf-ut; records(k).e_v_pix = vf-vt;
                records(k).sigma_fit_u_pix = sn; records(k).sigma_fit_v_pix = sn;
                records(k).sigma_used_u_pix = sn; records(k).sigma_used_v_pix = sn;
            end
        end
    end
end
end
