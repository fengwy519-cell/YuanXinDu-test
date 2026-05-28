function [coverage_table, summary] = task5_nominal_mc(preset_name, use_parfor, write_lut)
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
cfg = validate_pipeline_config(cfg);
fprintf('      N_jobs estimate = %d\n\n', mc_cfg.estimate_n_jobs);

% ============================================================
% Step 2: run_nominal_mc_matrix
% ============================================================
fprintf('[2/5] run_nominal_mc_matrix (%d jobs)\n', mc_cfg.estimate_n_jobs);
t_mc = tic;
[records, summary] = run_nominal_mc_matrix(mc_cfg, cfg);
fprintf('      done in %.1f s. success=%d / low_obs=%d / error=%d.\n\n', ...
    toc(t_mc), summary.n_success, summary.n_low_obs, summary.n_error);

% 持久化 records (供后续分析 / 复跑 coverage 不同 opts)
out_dir_mc = fullfile(proj_root, 'output', 'mc_nominal');
if ~exist(out_dir_mc, 'dir'), mkdir(out_dir_mc); end
ts = summary.timestamp_iso;
ts_safe = strrep(strrep(ts, ':', ''), '-', '');
records_path = fullfile(out_dir_mc, sprintf('records_%s.mat', ts_safe));
save(records_path, 'records', 'summary', '-v7');
fprintf('      records 已存: %s\n\n', records_path);

% ============================================================
% Step 3: compute_mc_coverage
% ============================================================
fprintf('[3/5] compute_mc_coverage\n');
coverage_table = compute_mc_coverage(records, struct('verbose', true));
fprintf('      done. %d (pattern, z) cells.\n\n', numel(coverage_table));

% 写 coverage CSV (人读 / Excel 用)
csv_path = fullfile(out_dir_mc, sprintf('coverage_%s.csv', ts_safe));
write_coverage_csv(coverage_table, csv_path);
fprintf('      CSV 已写: %s\n\n', csv_path);

% ============================================================
% Step 4: write_template_uncertainty_lut
% ============================================================
if write_lut
    fprintf('[4/5] write_template_uncertainty_lut\n');
    lut_path = cfg.template_uncertainty_lut_path;
    if ~strncmp(lut_path, '/', 1) && ~strncmp(lut_path, '~', 1)
        lut_path_abs = fullfile(proj_root, lut_path);
    else
        lut_path_abs = lut_path;
    end
    lut_struct = write_template_uncertainty_lut( ...
        coverage_table, lut_path_abs, summary);
    fprintf('      LUT 已写: %s\n', lut_path_abs);
    fprintf('      acceptance distribution: Pass=%d  LowWeight=%d  Reject=%d  unknown=%d\n', ...
        lut_struct.meta.n_pass, lut_struct.meta.n_lowweight, ...
        lut_struct.meta.n_reject, lut_struct.meta.n_unknown);
    fprintf('\n');
else
    fprintf('[4/5] write_template_uncertainty_lut  SKIPPED (write_lut=false)\n\n');
end

% ============================================================
% Step 5: acceptance 验收
% ============================================================
fprintf('[5/5] acceptance 验收 (HANDOFF §6.5)\n');

% (5.1) 总体 Pass 比例 — 用公共 classifier (与 LUT 一致)
classes = cell(numel(coverage_table), 1);
for kk = 1:numel(coverage_table)
    classes{kk} = classify_nominal_acceptance(coverage_table(kk));
end
n_pass = sum(strcmp(classes, 'Pass'));
n_lw   = sum(strcmp(classes, 'LowWeight'));
n_rej  = sum(strcmp(classes, 'Reject'));
n_unk  = sum(strcmp(classes, 'unknown'));
n_total = numel(coverage_table);
pass_pct = 100 * n_pass / max(1, n_total);
fprintf('      总体: Pass=%d/%d (%.0f%%)  LowWeight=%d  Reject=%d  unknown=%d\n', ...
    n_pass, n_total, pass_pct, n_lw, n_rej, n_unk);

% (5.2) HANDOFF §6.5 critical cells: A3/A4/B3 × z ∈ {-0.5, 0, +0.5}
critical_patterns = {'A3', 'A4', 'B3'};
critical_z = [-0.5, 0, 0.5];
n_critical_total = 0;
n_critical_pass  = 0;
critical_fails = {};
for p = 1:numel(critical_patterns)
    for z = 1:numel(critical_z)
        idx = find_cell(coverage_table, critical_patterns{p}, critical_z(z));
        if isempty(idx), continue; end
        n_critical_total = n_critical_total + 1;
        c1u = coverage_table(idx).coverage_1sigma_u;
        c1v = coverage_table(idx).coverage_1sigma_v;
        in_range = (c1u >= 0.63 && c1u <= 0.75 && c1v >= 0.63 && c1v <= 0.75);
        if in_range
            n_critical_pass = n_critical_pass + 1;
        else
            critical_fails{end+1} = sprintf('%s z=%+.1f: cov1σ=(%.3f, %.3f)', ...
                critical_patterns{p}, critical_z(z), c1u, c1v); %#ok<AGROW>
        end
    end
end
fprintf('      critical (A3/A4/B3 × z={-0.5,0,+0.5}): %d/%d 在 [0.63, 0.75]\n', ...
    n_critical_pass, n_critical_total);

acceptance_pass = (n_critical_total > 0) && (n_critical_pass == n_critical_total);

fprintf('\n================================================================\n');
if acceptance_pass
    fprintf('  Task 5D acceptance: PASS\n');
    fprintf('  → 可进入 Task 6 (stress + sigma_model + pattern/z acceptance)\n');
else
    fprintf('  Task 5D acceptance: FAIL\n');
    fprintf('  → 不要进 Task 6. 回 Task 3/4 检查 Jacobian / 渲染 / 优化 / σ_used 公式.\n');
    for k = 1:numel(critical_fails)
        fprintf('  - %s\n', critical_fails{k});
    end
end
fprintf('  总耗时: %.1f min\n', toc(t_total) / 60);
fprintf('================================================================\n\n');

% 写 ASCII summary
summary_path = fullfile(out_dir_mc, sprintf('summary_%s.txt', ts_safe));
write_summary_txt(summary_path, preset_name, summary, coverage_table, ...
    n_pass, n_lw, n_rej, n_unk, n_critical_pass, n_critical_total, ...
    critical_fails, acceptance_pass);
fprintf('summary 已写: %s\n', summary_path);

% 不在脚本里 error — 让调用方拿到返回值自己决定. 但状态字段附在 summary 上.
summary.acceptance_pass = acceptance_pass;
summary.n_critical_pass  = n_critical_pass;
summary.n_critical_total = n_critical_total;
summary.critical_fails   = critical_fails;

if nargout == 0
    if ~acceptance_pass
        error('task5_nominal_mc:acceptance_fail', ...
            'Critical cells %d/%d in [0.63, 0.75]', n_critical_pass, n_critical_total);
    end
end

end


% =========================================================================
function idx = find_cell(cov, pat, z_target)
% 找 (pattern, z_target 精确匹配) 的 cell idx; 没找到返回 [].
mask = strcmp({cov.pattern}, pat) & (abs([cov.z_mm] - z_target) < 1e-9);
idx = find(mask, 1);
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


function write_summary_txt(path, preset, summary, cov, ...
        n_pass, n_lw, n_rej, n_unk, n_crit_pass, n_crit_total, fails, acc_ok)
% summary_txt 内部也算一次 classify_nominal_acceptance (per-cell 表格用).
% 重复算一次比传 classes 参数干净.
fid = fopen(path, 'w');
if fid < 0, error('write_summary_txt:open_fail', '无法打开 %s', path); end
fprintf(fid, 'Task 5D Nominal MC summary\n');
fprintf(fid, '============================\n');
fprintf(fid, 'preset           : %s\n', preset);
fprintf(fid, 'timestamp        : %s\n', summary.timestamp_iso);
fprintf(fid, 'n_jobs           : %u\n', summary.n_jobs);
fprintf(fid, 'n_success        : %u\n', summary.n_success);
fprintf(fid, 'n_low_obs        : %u\n', summary.n_low_obs);
fprintf(fid, 'n_error          : %u\n', summary.n_error);
fprintf(fid, 'total_elapsed_s  : %.1f\n', summary.total_elapsed_s);
fprintf(fid, 'per_fit_mean_s   : %.3f\n', summary.per_fit_mean_s);
fprintf(fid, '\nacceptance distribution:\n');
fprintf(fid, '  Pass       %d\n', n_pass);
fprintf(fid, '  LowWeight  %d\n', n_lw);
fprintf(fid, '  Reject     %d\n', n_rej);
fprintf(fid, '  unknown    %d\n', n_unk);
fprintf(fid, '\ncritical cells (A3/A4/B3 × z={-0.5, 0, +0.5}):\n');
fprintf(fid, '  %d/%d in [0.63, 0.75]\n', n_crit_pass, n_crit_total);
if ~isempty(fails)
    fprintf(fid, '  fails:\n');
    for k = 1:numel(fails)
        fprintf(fid, '    - %s\n', fails{k});
    end
end
fprintf(fid, '\nacceptance_pass  : %d\n', acc_ok);
fprintf(fid, '\nper-cell coverage table:\n');
fprintf(fid, '  %-4s  %+5s  %4s  %7s  %7s  %5s  %5s  %s\n', ...
    'pat', 'z_mm', 'n', 'cov1σu', 'cov1σv', 'κu', 'κv', 'class');
for k = 1:numel(cov)
    c = cov(k);
    cls = classify_nominal_acceptance(c);
    fprintf(fid, '  %-4s  %+5.2f  %4u  %7.3f  %7.3f  %5.2f  %5.2f  %s\n', ...
        c.pattern, c.z_mm, c.n_seeds_used, ...
        c.coverage_1sigma_u, c.coverage_1sigma_v, c.kappa_u, c.kappa_v, ...
        cls);
end
fclose(fid);
end
