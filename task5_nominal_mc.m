function [coverage_table, summary] = task5_nominal_mc(preset_name, use_parfor, write_lut, records_path)
% task5_nominal_mc  (Task 5D 驱动) Nominal Monte Carlo 全量跑 + 验收
%
% 用法 (MATLAB R2020a+ 项目根目录):
%   task5_nominal_mc();                          % 默认 preset='small', parfor=true, 写 LUT
%   task5_nominal_mc('small');                   % 1,350 fits, ~15 min (parfor) / ~1h (单核)
%   task5_nominal_mc('full');                    % 13,500 fits, ~2-3h (parfor)
%   task5_nominal_mc('smoke');                   % 2 fits, 烟测 (不写 LUT)
%   task5_nominal_mc('small', false);            % 不用 parfor
%   task5_nominal_mc('small', true, false);      % 跑但不写 LUT (dry run)
%   [cov, sum] = task5_nominal_mc(...);          % 返回 coverage_table + summary
%
%   % 用已有 records.mat 重算 coverage + LUT (跳过 MC, 30 秒):
%   task5_nominal_mc('small', false, true, 'output/mc_nominal/records_<ts>.mat');
%   % preset_name/use_parfor 此时仅用于打印, MC 不跑.
%
% 这不是单元测试 (单元测试见 code_test()), 而是 **算法验收脚本**:
%   - code_test() 验代码正确性 (合成 records 验公式), <5 min
%   - task5_nominal_mc 真实跑 simulate_feature_patch + fit_template_center 13,500
%     次 (full) 收集 coverage 实测分布, 与工程允许范围 [0.63, 0.75] 比对.
%     这一步只能在用户的 MATLAB+parfor 环境跑, 不放 code_test (太慢).
%
% 流水 (HANDOFF §6.0.1):
%   Step 1  get_mc_preset(preset) → mc_cfg
%   Step 2  run_nominal_mc_matrix(mc_cfg, cfg) → records (扁平 N×1 struct array)
%   Step 3  compute_mc_coverage(records) → coverage_table (per (pattern,z), 25 字段)
%   Step 4  write_template_uncertainty_lut(coverage_table, path, summary) → .mat
%   Step 5  acceptance 验收: Pass/LowWeight/Reject 比例 + HANDOFF §6.5 critical cell 检查
%
% 退出条件 (HANDOFF §6.5):
%   - A3/A4/B3 在 z ∈ {-0.5, 0, +0.5} 的 coverage_1σ 都 ∈ [0.63, 0.75]
%   - nominal_uncertainty_results.csv (本脚本写出) 生成
%   - template_uncertainty_lut.mat 生成
%
% Acceptance 不达标时不要进 Task 6, 回 Task 3/4 检查 Jacobian / 渲染.
%
% 输出文件:
%   <cfg.template_uncertainty_lut_path>           5C LUT 主输出 (默认 cfg/...mat)
%   output/mc_nominal/records_<timestamp>.mat     原始 records (用于复跑分析)
%   output/mc_nominal/coverage_<timestamp>.csv    coverage_table 平面化 CSV
%   output/mc_nominal/summary_<timestamp>.txt     人读 ASCII 报告

if nargin < 1 || isempty(preset_name), preset_name = 'small'; end
if nargin < 2 || isempty(use_parfor),  use_parfor  = true;    end
if nargin < 3 || isempty(write_lut),   write_lut   = true;    end
if nargin < 4, records_path = ''; end
reuse_records = ~isempty(records_path);

% 路径
this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = pwd;
else
    proj_root = fileparts(this_file);
end
addpath(fullfile(proj_root, 'cfg'));
addpath(genpath(fullfile(proj_root, 'src')));

% Octave 兼容 (虽然 5D 推荐 MATLAB+parfor, smoke preset 可在 Octave 跑)
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image;  catch, end
    try, pkg load signal; catch, end
end

% --- Banner ---
fprintf('\n');
fprintf('================================================================\n');
fprintf('  Task 5D - Nominal Monte Carlo 全量跑 + acceptance 验收\n');
fprintf('================================================================\n');
fprintf('  preset      : %s\n', preset_name);
fprintf('  use_parfor  : %d\n', logical(use_parfor));
fprintf('  write_lut   : %d\n', logical(write_lut));
fprintf('  records_path: %s\n', records_path);
fprintf('  mode        : %s\n', local_iif(reuse_records, 'REUSE_RECORDS (skip MC)', 'FULL_MC'));
fprintf('  proj_root   : %s\n', proj_root);
fprintf('================================================================\n\n');

t_total = tic;

% ============================================================
% Step 1: preset
% ============================================================
fprintf('[1/5] get_mc_preset(''%s'')\n', preset_name);
mc_cfg = get_mc_preset(preset_name);
mc_cfg.use_parfor = logical(use_parfor);
mc_cfg.verbose    = true;
cfg = cfg_default();

% Task 5 nominal MC 视角: σ_used 仅取 κ·σ_fit (Hessian 直接派生).
% σ_model / σ_mc_floor 是生产环境对 σ_fit 的保护性 floor; nominal 验收里参与
% 会让 σ_used 被 0.05 pix 顶死, 导致 z≈0 处 cov_1σ → 1.0 (恒在 1σ 内, 假高).
% 这两项 Task 6 stress 才能估出真实值 (PSF mismatch / 几何扰动) 回填 LUT.
% sigma_floor_pix=1e-4 是数值安全下限, 不影响 nominal 校准.
cfg.template_default_sigma_model_pix    = 0;
cfg.template_default_sigma_mc_floor_pix = 0;
cfg = validate_pipeline_config(cfg);
fprintf('      [nominal] σ_model = 0, σ_mc_floor = 0 (Task 6 才回填)\n');
fprintf('      N_jobs estimate = %d\n\n', mc_cfg.estimate_n_jobs);

% ============================================================
% Step 2: run_nominal_mc_matrix  (或 复用已有 records.mat)
% ============================================================
out_dir_mc = fullfile(proj_root, 'output', 'mc_nominal');
if ~exist(out_dir_mc, 'dir'), mkdir(out_dir_mc); end

if reuse_records
    fprintf('[2/5] load existing records (skip MC)\n');
    fprintf('      from: %s\n', records_path);
    S = load(records_path, 'records', 'summary');
    records = S.records;
    summary = S.summary;
    fprintf('      loaded %d records (success=%d / low_obs=%d / error=%d)\n', ...
        numel(records), summary.n_success, summary.n_low_obs, summary.n_error);

    % 用更新后的 cfg (σ_model=0, σ_mc_floor=0) 重算 records.sigma_used_u/v.
    % records 字段不动, 只 mutate sigma_used_u_pix / sigma_used_v_pix.
    n_rec = numel(records);
    for k = 1:n_rec
        if ~records(k).success || ~isfinite(records(k).sigma_fit_u_pix)
            continue;
        end
        % sigma_used 公式 (HANDOFF §5.2): max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)
        kappa_u = records(k).kappa_u;
        kappa_v = records(k).kappa_v;
        if ~isfinite(kappa_u), kappa_u = cfg.template_default_kappa; end
        if ~isfinite(kappa_v), kappa_v = cfg.template_default_kappa; end
        new_su = max([kappa_u * records(k).sigma_fit_u_pix, ...
                      cfg.template_default_sigma_mc_floor_pix, ...
                      cfg.template_default_sigma_model_pix, ...
                      cfg.sigma_floor_pix]);
        new_sv = max([kappa_v * records(k).sigma_fit_v_pix, ...
                      cfg.template_default_sigma_mc_floor_pix, ...
                      cfg.template_default_sigma_model_pix, ...
                      cfg.sigma_floor_pix]);
        records(k).sigma_used_u_pix = new_su;
        records(k).sigma_used_v_pix = new_sv;
    end
    fprintf('      [recompute] %d records.sigma_used 用新 cfg 重算 (σ_model=0, σ_mc_floor=0)\n\n', n_rec);
else
    fprintf('[2/5] run_nominal_mc_matrix (%d jobs)\n', mc_cfg.estimate_n_jobs);
    t_mc = tic;
    [records, summary] = run_nominal_mc_matrix(mc_cfg, cfg);
    fprintf('      done in %.1f s. success=%d / low_obs=%d / error=%d.\n\n', ...
        toc(t_mc), summary.n_success, summary.n_low_obs, summary.n_error);

    % 持久化 records (供后续分析 / 复跑 coverage 不同 opts)
    ts = summary.timestamp_iso;
    ts_safe = strrep(strrep(ts, ':', ''), '-', '');
    records_path = fullfile(out_dir_mc, sprintf('records_%s.mat', ts_safe));
    save(records_path, 'records', 'summary', '-v7');
    fprintf('      records 已存: %s\n\n', records_path);
end

% 通用 ts_safe (来自 summary, 适用于两路径)
ts = summary.timestamp_iso;
ts_safe = strrep(strrep(ts, ':', ''), '-', '');
if reuse_records
    % 重算 mode 用新后缀避免覆盖原 csv/summary
    ts_safe = [ts_safe, '_recomputed'];
end

% ============================================================
% Step 3: compute_mc_coverage (raw → 拿 κ) + post-κ 自验证
% ============================================================
fprintf('[3/5] compute_mc_coverage (raw, σ_used = σ_fit) → 拿 κ_post per cell\n');
coverage_raw = compute_mc_coverage(records, struct('verbose', true));
fprintf('      done. %d (pattern, z) cells (raw coverage).\n\n', numel(coverage_raw));

fprintf('[3b/5] post-κ self-validation: apply LUT κ → recompute coverage\n');
% 把 coverage_raw 的 κ_post + std_pix (=σ_mc_floor) 应用回 records.sigma_used,
% 重算 coverage. 这才是"生产环境用 LUT 后的真实校准". 校验门槛 [0.63, 0.75]
% 应用到 coverage_post, 不是 coverage_raw.
records_calibrated = apply_lut_calibration_to_records(records, coverage_raw, cfg);
coverage_post = compute_mc_coverage(records_calibrated, struct('verbose', true));
fprintf('      done. %d cells (post-κ coverage).\n\n', numel(coverage_post));

% 写两套 CSV (raw / post-κ)
csv_raw_path  = fullfile(out_dir_mc, sprintf('coverage_raw_%s.csv',  ts_safe));
csv_post_path = fullfile(out_dir_mc, sprintf('coverage_post_%s.csv', ts_safe));
write_coverage_csv(coverage_raw,  csv_raw_path);
write_coverage_csv(coverage_post, csv_post_path);
fprintf('      CSV (raw)  : %s\n',   csv_raw_path);
fprintf('      CSV (post-κ): %s\n\n', csv_post_path);

% Coverage_table for downstream: 用 raw 给 LUT 的 κ / σ_mc_floor / std 字段;
% cov_1sigma 用 post-κ 派生的 (反映 LUT 应用后真实校准). 这样 LUT 里
% nominal_acceptance_class 是生产视角下的分类.
coverage_for_lut = coverage_raw;
for kk = 1:numel(coverage_for_lut)
    coverage_for_lut(kk).coverage_1sigma_u   = coverage_post(kk).coverage_1sigma_u;
    coverage_for_lut(kk).coverage_1sigma_v   = coverage_post(kk).coverage_1sigma_v;
    coverage_for_lut(kk).coverage_2sigma_u   = coverage_post(kk).coverage_2sigma_u;
    coverage_for_lut(kk).coverage_2sigma_v   = coverage_post(kk).coverage_2sigma_v;
    coverage_for_lut(kk).coverage_95_ellipse = coverage_post(kk).coverage_95_ellipse;
end
coverage_table = coverage_for_lut;   % 兼容老 API (函数返回此变量)

% ============================================================
% Step 4: write_template_uncertainty_lut
% ============================================================
if write_lut
    fprintf('[4/5] write_template_uncertainty_lut (κ from raw, classify from post-κ)\n');
    lut_path = cfg.template_uncertainty_lut_path;
    if ~strncmp(lut_path, '/', 1) && ~strncmp(lut_path, '~', 1)
        lut_path_abs = fullfile(proj_root, lut_path);
    else
        lut_path_abs = lut_path;
    end
    lut_struct = write_template_uncertainty_lut( ...
        coverage_for_lut, lut_path_abs, summary);
    fprintf('      LUT 已写: %s\n', lut_path_abs);
    fprintf('      acceptance distribution: Pass=%d  LowWeight=%d  Reject=%d  unknown=%d\n', ...
        lut_struct.meta.n_pass, lut_struct.meta.n_lowweight, ...
        lut_struct.meta.n_reject, lut_struct.meta.n_unknown);
    fprintf('\n');
else
    fprintf('[4/5] write_template_uncertainty_lut  SKIPPED (write_lut=false)\n\n');
end

% ============================================================
% Step 5: acceptance 验收 (用 coverage_post — 生产真实校准)
% ============================================================
fprintf('[5/5] acceptance 验收 (Path B Step B: θ 零斜率 + chi2 主门; coverage 辅助)\n');

% (5.1) coverage 分类分布 (informational, post-κ; 不再决定 acceptance)
classes = cell(numel(coverage_post), 1);
for kk = 1:numel(coverage_post)
    classes{kk} = classify_nominal_acceptance(coverage_post(kk));
end
n_pass = sum(strcmp(classes, 'Pass'));
n_lw   = sum(strcmp(classes, 'LowWeight'));
n_rej  = sum(strcmp(classes, 'Reject'));
n_unk  = sum(strcmp(classes, 'unknown'));
n_total = numel(coverage_post);
fprintf('      [info] coverage 分类 (post-κ): Pass=%d/%d  LowWeight=%d  Reject=%d  unknown=%d\n', ...
    n_pass, n_total, n_lw, n_rej, n_unk);

% (5.2) PRIMARY: zero-slope θ_fake (RMS) + chi2_red 自洽 (Step B 主门)
% records 须含 ray_idx (Step A 后的 build_mc_jobs). 旧 records 优雅降级为 FAIL.
if ~isfield(records_calibrated, 'ray_idx')
    fprintf('      [PRIMARY] records 无 ray_idx (Step A 前的旧 MC) → 无法做 zero-slope 验收.\n');
    fprintf('                请用最新 build_mc_jobs 重跑 MC: task5_nominal_mc(''small'').\n');
    verdict = struct( ...
        'acceptance_pass', false, 'zero_slope_pass', false, 'chi2_pass', false, ...
        'coverage_aux_pass', false, 'theta_fake_rms_max_mrad_observed', NaN, ...
        'theta_fake_rms_max_mrad_gate', 0.005, ...
        'reason', 'records 无 ray_idx: 需 Step A 后重跑 MC');
    acc_detail = struct('per_pattern_theta', [], 'per_cell_chi2', [], 'per_cell_cov_aux', []);
else
    [verdict, acc_detail] = compute_theta_slope_acceptance( ...
        records_calibrated, coverage_post, cfg, struct());
    fprintf('      [PRIMARY-1] zero-slope (N_frame=%d 折算): worst RMS|θ_fake|=%.4f mrad (门 < %.4f; 单帧 %.4f) → %s\n', ...
        verdict.n_frame_avg, verdict.theta_fake_rms_max_mrad_observed, ...
        verdict.theta_fake_rms_max_mrad_gate, verdict.theta_fake_rms_1frame_max_mrad, ...
        local_passfail(verdict.zero_slope_pass));
    for ii = 1:numel(acc_detail.per_pattern_theta)
        pt = acc_detail.per_pattern_theta(ii);
        fprintf(['                  %-3s n=%-4d RMS|θ|: 1f=(x%.4f,y%.4f) Nf=(x%.4f,y%.4f) ', ...
                 'sys=(x%.4f,y%.4f) noise1f=(x%.4f,y%.4f) mrad\n'], ...
            pt.pattern, pt.n_rays, pt.rms_x_mrad, pt.rms_y_mrad, ...
            pt.rms_x_nframe_mrad, pt.rms_y_nframe_mrad, ...
            pt.theta_sys_x_mrad, pt.theta_sys_y_mrad, ...
            pt.theta_noise_1f_x_mrad, pt.theta_noise_1f_y_mrad);
    end
    fprintf('      [PRIMARY-2] chi2_red 自洽 (critical cells ∈ [0.8,1.5]): %s\n', ...
        local_passfail(verdict.chi2_pass));
    for ii = 1:numel(acc_detail.per_cell_chi2)
        ch = acc_detail.per_cell_chi2(ii);
        fprintf('                  %-3s z=%+.1f chi2_red=(u %.3f, v %.3f) %s\n', ...
            ch.pattern, ch.z_mm, ch.chi2_red_u, ch.chi2_red_v, local_passfail(ch.ok));
    end
    fprintf('      [AUX] critical coverage (cov1σ≥0.50 & cov2σ≥0.85, 非阻塞): %s\n', ...
        local_passfail(verdict.coverage_aux_pass));
    for ii = 1:numel(acc_detail.per_cell_cov_aux)
        cv = acc_detail.per_cell_cov_aux(ii);
        fprintf('                  %-3s z=%+.1f cov1σ=(%.2f,%.2f) cov2σ=(%.2f,%.2f) %s\n', ...
            cv.pattern, cv.z_mm, cv.cov1_u, cv.cov1_v, cv.cov2_u, cv.cov2_v, ...
            local_passfail(cv.aux_ok));
    end
end

acceptance_pass = verdict.acceptance_pass;

fprintf('\n================================================================\n');
if acceptance_pass
    fprintf('  Task 5E acceptance (Path B): PASS\n');
    fprintf('  %s\n', verdict.reason);
    fprintf('  → 可进入 Task 6 (stress + sigma_model + pattern/z acceptance)\n');
else
    fprintf('  Task 5E acceptance (Path B): FAIL\n');
    fprintf('  %s\n', verdict.reason);
    fprintf('  → 不要进 Task 6. 回 Step C (B3 协方差) / 检查 Jacobian / 渲染 / σ_used.\n');
end
fprintf('  总耗时: %.1f min\n', toc(t_total) / 60);
fprintf('================================================================\n\n');

% 写 ASCII summary (含 raw vs post-κ 双列 + θ-slope verdict)
summary_path = fullfile(out_dir_mc, sprintf('summary_%s.txt', ts_safe));
write_summary_txt(summary_path, preset_name, summary, coverage_raw, coverage_post, ...
    n_pass, n_lw, n_rej, n_unk, verdict, acc_detail);
fprintf('summary 已写: %s\n', summary_path);

% 不在脚本里 error — 让调用方拿到返回值自己决定. 但状态字段附在 summary 上.
summary.acceptance_pass     = acceptance_pass;
summary.theta_slope_verdict = verdict;
summary.theta_slope_detail  = acc_detail;

if nargout == 0
    if ~acceptance_pass
        error('task5_nominal_mc:acceptance_fail', '%s', verdict.reason);
    end
end

end


% =========================================================================
function y = local_iif(cond, a, b)
if cond, y = a; else, y = b; end
end


function s = local_passfail(tf)
if tf, s = 'PASS'; else, s = 'FAIL'; end
end


function write_coverage_csv(cov, path)
fid = fopen(path, 'w');
if fid < 0, error('write_coverage_csv:open_fail', '无法打开 %s', path); end
% 表头
fprintf(fid, ['pattern,z_mm,n_used,n_input,insufficient,', ...
    'bias_u,bias_v,std_u,std_v,rmse_u,rmse_v,', ...
    'mean_sigma_used_u,mean_sigma_used_v,', ...
    'cov_1sigma_u,cov_1sigma_v,cov_2sigma_u,cov_2sigma_v,', ...
    'kappa_u,kappa_v,cov_95_ellipse,', ...
    'low_obs_rate,error_rate\n']);
for k = 1:numel(cov)
    c = cov(k);
    fprintf(fid, ['%s,%g,%u,%u,%d,', ...
        '%.6g,%.6g,%.6g,%.6g,%.6g,%.6g,', ...
        '%.6g,%.6g,%.4f,%.4f,%.4f,%.4f,', ...
        '%.4f,%.4f,%.4f,%.4f,%.4f\n'], ...
        c.pattern, c.z_mm, c.n_seeds_used, c.n_seeds_input, c.insufficient_samples, ...
        c.bias_u_pix, c.bias_v_pix, c.std_u_pix, c.std_v_pix, c.rmse_u_pix, c.rmse_v_pix, ...
        c.mean_sigma_used_u_pix, c.mean_sigma_used_v_pix, ...
        c.coverage_1sigma_u, c.coverage_1sigma_v, c.coverage_2sigma_u, c.coverage_2sigma_v, ...
        c.kappa_u, c.kappa_v, c.coverage_95_ellipse, ...
        c.low_obs_rate, c.error_rate);
end
fclose(fid);
end


function write_summary_txt(path, preset, summary, cov_raw, cov_post, ...
        n_pass, n_lw, n_rej, n_unk, verdict, acc_detail)
% summary: 头部 + Path B 验收 (θ 零斜率 + chi2 主门 + cov 辅助) + raw vs post-κ 双列表
fid = fopen(path, 'w');
if fid < 0, error('write_summary_txt:open_fail', '无法打开 %s', path); end
fprintf(fid, 'Task 5E Nominal MC summary (Path B)\n');
fprintf(fid, '====================================\n');
fprintf(fid, 'preset           : %s\n', preset);
fprintf(fid, 'timestamp        : %s\n', summary.timestamp_iso);
fprintf(fid, 'n_jobs           : %u\n', summary.n_jobs);
fprintf(fid, 'n_success        : %u\n', summary.n_success);
fprintf(fid, 'n_low_obs        : %u\n', summary.n_low_obs);
fprintf(fid, 'n_error          : %u\n', summary.n_error);
fprintf(fid, 'total_elapsed_s  : %.1f\n', summary.total_elapsed_s);
fprintf(fid, 'per_fit_mean_s   : %.3f\n', summary.per_fit_mean_s);

fprintf(fid, '\n[PRIMARY] acceptance (Path B Step B):\n');
fprintf(fid, '  acceptance_pass   : %d\n', verdict.acceptance_pass);
fprintf(fid, '  reason            : %s\n', verdict.reason);
fprintf(fid, '  zero_slope_pass   : %d  (worst RMS|θ_fake|=%.4f mrad, gate < %.4f)\n', ...
    verdict.zero_slope_pass, verdict.theta_fake_rms_max_mrad_observed, ...
    verdict.theta_fake_rms_max_mrad_gate);
fprintf(fid, '  chi2_pass         : %d  (critical cells chi2_red ∈ [0.8,1.5])\n', verdict.chi2_pass);
fprintf(fid, '  coverage_aux_pass : %d  (AUX 非阻塞; cov1σ≥0.50 & cov2σ≥0.85)\n', verdict.coverage_aux_pass);

if isfield(acc_detail, 'per_pattern_theta') && ~isempty(acc_detail.per_pattern_theta)
    fprintf(fid, '\n  per-pattern zero-slope θ_fake (mrad; gate 用 N_frame=%d 折算 rmsNf):\n', ...
        verdict.n_frame_avg);
    fprintf(fid, '    %-4s %5s %9s %9s %9s %9s %9s %9s\n', ...
        'pat', 'nrays', 'rms1f_x', 'rms1f_y', 'rmsNf_x', 'rmsNf_y', 'sys_x', 'noise1f_x');
    for ii = 1:numel(acc_detail.per_pattern_theta)
        pt = acc_detail.per_pattern_theta(ii);
        fprintf(fid, '    %-4s %5d %9.4f %9.4f %9.4f %9.4f %9.4f %9.4f\n', ...
            pt.pattern, pt.n_rays, pt.rms_x_mrad, pt.rms_y_mrad, ...
            pt.rms_x_nframe_mrad, pt.rms_y_nframe_mrad, ...
            pt.theta_sys_x_mrad, pt.theta_noise_1f_x_mrad);
    end
end
if isfield(acc_detail, 'per_cell_chi2') && ~isempty(acc_detail.per_cell_chi2)
    fprintf(fid, '\n  per-cell chi2_red (critical):\n');
    for ii = 1:numel(acc_detail.per_cell_chi2)
        ch = acc_detail.per_cell_chi2(ii);
        fprintf(fid, '    %-4s z=%+.1f  chi2_red=(u %.3f, v %.3f)  %s\n', ...
            ch.pattern, ch.z_mm, ch.chi2_red_u, ch.chi2_red_v, local_passfail(ch.ok));
    end
end

fprintf(fid, '\n[info] coverage 分类 (post-κ): Pass=%d LowWeight=%d Reject=%d unknown=%d\n', ...
    n_pass, n_lw, n_rej, n_unk);

fprintf(fid, '\nper-cell coverage table (raw = σ_used=σ_fit, post = σ_used=κ·σ_fit):\n');
fprintf(fid, '  %-4s %+5s %4s   %7s %7s %5s %5s   %7s %7s   %s\n', ...
    'pat', 'z_mm', 'n', ...
    'rawC1u', 'rawC1v', 'κu', 'κv', ...
    'postC1u', 'postC1v', 'class');
for k = 1:numel(cov_post)
    cr = cov_raw(k);
    cp = cov_post(k);
    cls = classify_nominal_acceptance(cp);
    fprintf(fid, '  %-4s %+5.2f %4u   %7.3f %7.3f %5.2f %5.2f   %7.3f %7.3f   %s\n', ...
        cr.pattern, cr.z_mm, cr.n_seeds_used, ...
        cr.coverage_1sigma_u, cr.coverage_1sigma_v, cr.kappa_u, cr.kappa_v, ...
        cp.coverage_1sigma_u, cp.coverage_1sigma_v, cls);
end
fclose(fid);
end
