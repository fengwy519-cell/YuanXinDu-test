function out = run_zero_telecentric_bias_sweep(cfg, opts)
% run_zero_telecentric_bias_sweep  零远心度伪斜率 QC 扫描 (统计判据)
%
% 注入 θ_truth = 0, 对每个 pattern 跑真实流水线, 检查算法是否"无中生有"伪造斜率。
%
% 判据 (重要): 单次测量的 θ̂ 本身就有 ~σ_θ 的随机散布(0.01–0.02 mrad), 所以**不能**
% 用比 σ_θ 还小的绝对阈值(如 0.010)判 —— 那是在卡噪声而非偏置。正确判据是
% **统计一致性**: |θ̂| 是否落在自身不确定度内 →
%   zscore = |θ̂| / σ_θ ;  pass = max(zscore_x, zscore_y) ≤ cfg.zero_slope_qc_k_sigma (默认 2)。
% 含义: "这次测量与 θ=0 统计一致"(无显著伪斜率)。要检验**系统**偏置是否真的为 0,
% 需多相位平均 → 用 reliability/run_nominal_validation (本脚本是单次现场 QC)。
%
% 用法:
%   out = run_zero_telecentric_bias_sweep();              % 默认 cfg + pattern 集
%   out = run_zero_telecentric_bias_sweep(cfg, opts);
% opts: .pattern_list (默认 {'A1','A2','A3','B3'}) / .N_frame / .seed_base / .verbose
%
% 输出 out:
%   .rows  struct array: pattern / theta_x_mrad / theta_y_mrad /
%          sigma_theta_x_mrad / sigma_theta_y_mrad / zscore_x / zscore_y / qc_pass
%   .max_zscore / .k_sigma / .max_abs_theta_mrad / .zero_slope_qc_pass

if nargin < 1 || isempty(cfg), cfg = cfg_default(); end
if nargin < 2, opts = struct(); end
if ~isfield(opts, 'pattern_list'), opts.pattern_list = {'A1','A2','A3','B3'}; end
if ~isfield(opts, 'verbose'),      opts.verbose = false; end
if isfield(cfg, 'zero_slope_qc_k_sigma'), k = cfg.zero_slope_qc_k_sigma; else, k = 2; end

if isfield(cfg, 'sensor_center_u_pix'), uc = cfg.sensor_center_u_pix; else, uc = 2560; end
if isfield(cfg, 'sensor_center_v_pix'), vc = cfg.sensor_center_v_pix; else, vc = 2560; end
field_uv = struct('u_sensor_pix', uc, 'v_sensor_pix', vc, 'field_id', 0);
truth0 = struct('theta_x_obj_truth_mrad', 0, 'theta_y_obj_truth_mrad', 0, ...
                'stage_apparent_x_mrad', 0, 'stage_apparent_y_mrad', 0, ...
                'test_mode_str', 'object');

pat = opts.pattern_list;
rows = repmat(struct('pattern','', 'theta_x_mrad',NaN, 'theta_y_mrad',NaN, ...
                     'sigma_theta_x_mrad',NaN, 'sigma_theta_y_mrad',NaN, ...
                     'zscore_x',NaN, 'zscore_y',NaN, 'qc_pass',false), numel(pat), 1);
max_z = 0; max_abs = 0;

run_opts = opts;
run_opts.viz_level     = 'low';
run_opts.full_pipeline = false;
run_opts.verbose       = false;     % 不让 per-z 诊断刷屏 (本脚本只看反算结果)
ws = warning('off', 'wls_qr_fit:large_chi2');   % 大 chi2 是预期(残差>误差棒); 静默
restore_w = onCleanup(@() warning(ws));

for i = 1:numel(pat)
    res = run_pattern_telecentricity(pat{i}, field_uv, truth0, cfg, run_opts);
    rows(i).pattern = pat{i};
    if isfield(res,'qc_pass') && res.qc_pass
        tx = res.theta_x_recovered_mrad; ty = res.theta_y_recovered_mrad;
        sx = max(res.sigma_theta_x_mrad, eps); sy = max(res.sigma_theta_y_mrad, eps);
        rows(i).theta_x_mrad = tx; rows(i).theta_y_mrad = ty;
        rows(i).sigma_theta_x_mrad = res.sigma_theta_x_mrad;
        rows(i).sigma_theta_y_mrad = res.sigma_theta_y_mrad;
        rows(i).zscore_x = abs(tx)/sx; rows(i).zscore_y = abs(ty)/sy;
        zmax = max(rows(i).zscore_x, rows(i).zscore_y);
        rows(i).qc_pass = zmax <= k;
        max_z = max(max_z, zmax);
        max_abs = max(max_abs, max(abs(tx), abs(ty)));
    else
        rows(i).qc_pass = false;   % 无法反算 = 保守判 fail
    end
    if opts.verbose
        if rows(i).qc_pass, tag = 'PASS'; else, tag = 'FAIL'; end
        fprintf('  %-3s: θ=(%+.4f,%+.4f)  σ_θ=(%.4f,%.4f)  z=(%.2f,%.2f)σ  [%s]\n', ...
            pat{i}, rows(i).theta_x_mrad, rows(i).theta_y_mrad, ...
            rows(i).sigma_theta_x_mrad, rows(i).sigma_theta_y_mrad, ...
            rows(i).zscore_x, rows(i).zscore_y, tag);
    end
end

out = struct();
out.rows               = rows;
out.max_zscore         = max_z;
out.k_sigma            = k;
out.max_abs_theta_mrad = max_abs;
out.zero_slope_qc_pass = all([rows.qc_pass]);

if opts.verbose
    if out.zero_slope_qc_pass, tag = 'PASS'; else, tag = 'FAIL'; end
    fprintf('zero-slope QC: max z-score=%.2fσ vs 阈值 %gσ (max|θ̂|=%.4f mrad) → %s\n', ...
        out.max_zscore, k, out.max_abs_theta_mrad, tag);
end
end
