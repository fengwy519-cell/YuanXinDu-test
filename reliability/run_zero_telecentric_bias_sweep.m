function out = run_zero_telecentric_bias_sweep(cfg, opts)
% run_zero_telecentric_bias_sweep  (Task 7) 零远心度伪斜率 QC 扫描
%
% 注入 θ_truth = 0, 对每个 pattern 跑真实流水线 (simulate→fit→per_zpoint→
% per_feature_round), 检查算法是否"无中生有"伪造出斜率。
%   zero_slope_qc_pass = (所有 pattern 的 |θ̂_x|,|θ̂_y| < cfg.zero_slope_qc_threshold_mrad)
% 这是"算法不伪造远心度"的现场 QC: 实测时可对**已知近零远心度的参考/标定靶**跑,
% 验证算法本身不引入系统斜率 (与 reliability/mc/validate_nominal_deliverable 的
% 仿真无偏验证互补; 后者要 records, 本脚本直接端到端跑指定 pattern)。
%
% 用法 (本机 MATLAB; 走 legacy 拟合需 Optimization Toolbox):
%   out = run_zero_telecentric_bias_sweep();              % 默认 cfg + 默认 pattern 集
%   out = run_zero_telecentric_bias_sweep(cfg, opts);
% opts (透传 run_pattern_telecentricity):
%   .pattern_list  默认 {'A1','A2','A3','B3'} (排除已弃用 A4)
%   .N_frame .N_z .N_z_min .seed_base .verbose
%
% 输出 out:
%   .rows                 struct array: pattern/theta_x_mrad/theta_y_mrad/theta_mag_mrad/max_abs_mrad/qc_pass
%   .max_abs_theta_mrad   全 pattern 最大 |θ̂_x 或 y|
%   .threshold_mrad       = cfg.zero_slope_qc_threshold_mrad
%   .zero_slope_qc_pass   logical

if nargin < 1 || isempty(cfg), cfg = cfg_default(); end
if nargin < 2, opts = struct(); end
if ~isfield(opts, 'pattern_list'), opts.pattern_list = {'A1','A2','A3','B3'}; end
if ~isfield(opts, 'verbose'),      opts.verbose = false; end

% sensor 视场点 (isolated 仿真中仅 metadata)
if isfield(cfg, 'sensor_center_u_pix'), uc = cfg.sensor_center_u_pix; else, uc = 2560; end
if isfield(cfg, 'sensor_center_v_pix'), vc = cfg.sensor_center_v_pix; else, vc = 2560; end
field_uv = struct('u_sensor_pix', uc, 'v_sensor_pix', vc, 'field_id', 0);

truth0 = struct('theta_x_obj_truth_mrad', 0, 'theta_y_obj_truth_mrad', 0, ...
                'stage_apparent_x_mrad', 0, 'stage_apparent_y_mrad', 0, ...
                'test_mode_str', 'object');

pat = opts.pattern_list;
thr = cfg.zero_slope_qc_threshold_mrad;
rows = repmat(struct('pattern','', 'theta_x_mrad',NaN, 'theta_y_mrad',NaN, ...
                     'theta_mag_mrad',NaN, 'max_abs_mrad',NaN, 'qc_pass',false), ...
              numel(pat), 1);
max_abs_all = 0;

run_opts = opts;
run_opts.viz_level     = 'low';
run_opts.full_pipeline = false;     % 不需要 global_synth/verdict, 只看反算 θ̂

for i = 1:numel(pat)
    res = run_pattern_telecentricity(pat{i}, field_uv, truth0, cfg, run_opts);
    rows(i).pattern = pat{i};
    if res.qc_pass
        ax = max(abs(res.theta_x_recovered_mrad), abs(res.theta_y_recovered_mrad));
        rows(i).theta_x_mrad   = res.theta_x_recovered_mrad;
        rows(i).theta_y_mrad   = res.theta_y_recovered_mrad;
        rows(i).theta_mag_mrad = res.theta_recovered_mrad;
        rows(i).max_abs_mrad   = ax;
        rows(i).qc_pass        = ax < thr;
        max_abs_all = max(max_abs_all, ax);
    else
        rows(i).qc_pass = false;        % 无法反算 = 保守判 fail
    end
    if opts.verbose
        if rows(i).qc_pass, tag = 'PASS'; else, tag = 'FAIL'; end
        fprintf('  %-3s: θ_x=%+.4f  θ_y=%+.4f mrad  [%s]\n', ...
            pat{i}, rows(i).theta_x_mrad, rows(i).theta_y_mrad, tag);
    end
end

out = struct();
out.rows               = rows;
out.max_abs_theta_mrad = max_abs_all;
out.threshold_mrad     = thr;
out.zero_slope_qc_pass = all([rows.qc_pass]);

if opts.verbose
    if out.zero_slope_qc_pass, tag = 'PASS'; else, tag = 'FAIL'; end
    fprintf('zero-slope QC: max|θ̂|=%.4f mrad vs 阈值 %.4f → %s\n', ...
        out.max_abs_theta_mrad, out.threshold_mrad, tag);
end
end
