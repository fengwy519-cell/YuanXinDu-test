function [verdict, summary] = run_nominal_validation(preset_name, use_parfor, records_path)
% run_nominal_validation  (Nominal MC 验收驱动 — §6 真实链路口径)
%
% 跑 (或复用) MC per-frame records, 过【真实交付物链路】per_zpoint→per_feature_round
% 每相位验 κ_θ_real = std(θ̂)/mean(交付物 U_kx), 核交付物 U(θ) 是否诚实(覆盖真实散布)。
%
% 用法 (MATLAB R2020a+ 项目根目录):
%   run_nominal_validation();                  % preset='small', parfor=true, 跑 MC + 验证
%   run_nominal_validation('small');           % 4500 fits, ~30-90min(parfor)
%   run_nominal_validation('full');            % 13500 fits
%   run_nominal_validation('small', false);    % 不用 parfor
%   % 复用已存 records (跳过 MC, 秒级):
%   run_nominal_validation('small', false, 'output/mc_nominal/records_<ts>.mat');
%   [v, s] = run_nominal_validation(...);      % 返回 verdict + summary
%
% 这不是单元测试 (单测见 code_test(): test_validate_nominal_deliverable 合成验公式);
% 而是算法验收脚本: 真实跑 simulate+fit 收集 records, 再过真实链路核 U(θ) 诚实性。
% 只在用户 MATLAB+parfor 环境跑 (重负载), 不放 code_test。
%
% === §6 重构记录 ===
% 旧版编排 compute_mc_coverage(κ)/apply_lut_calibration/write_template_uncertainty_lut/
% classify_nominal_acceptance/compute_theta_slope_acceptance —— 这些校准的是 per-frame
% σ_used 旁路量(E1)、统计同义反复(E2)、κ_θ 被相位相关偶 bias 污染(E13)。已全部退役。
% 现在直接验【交付物自报的 U(θ)】: κ_θ_real ≤ 1 即诚实。详见 ERROR_LOG §6 / E1/E2/E10/E13。
%
% 输出:
%   verdict  validate_nominal_deliverable 输出 (.pass / .worst_kappa_real / .per_pattern / ...)
%   summary  run_nominal_mc_matrix 输出 (n_jobs/n_success/timing/...) + .verdict 附加

if nargin < 1 || isempty(preset_name), preset_name = 'small'; end
if nargin < 2 || isempty(use_parfor),  use_parfor  = true;    end
if nargin < 3, records_path = ''; end
reuse_records = ~isempty(records_path);

% 路径
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = pwd; else, proj_root = fileparts(this_file); end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image;  catch, end
    try, pkg load optim;  catch, end
end

cfg = cfg_default();

fprintf('\n================================================================\n');
fprintf('  Nominal Monte Carlo 验收 (§6 真实交付物链路口径)\n');
fprintf('================================================================\n');
fprintf('  preset      : %s\n', preset_name);
fprintf('  use_parfor  : %d\n', logical(use_parfor));
fprintf('  mode        : %s\n', local_iif(reuse_records, 'REUSE_RECORDS (skip MC)', 'FULL_MC'));
fprintf('================================================================\n\n');

t_total = tic;
out_dir_mc = fullfile(proj_root, 'output', 'mc_nominal');
if ~exist(out_dir_mc, 'dir'), mkdir(out_dir_mc); end

% ============================================================
% Step 1: 取 (或复用) records
% ============================================================
if reuse_records
    fprintf('[1/2] load existing records (skip MC)\n      from: %s\n', records_path);
    S = load(records_path, 'records', 'summary');
    records = S.records;
    if isfield(S, 'summary'), summary = S.summary; else, summary = struct(); end
    fprintf('      loaded %d records\n\n', numel(records));
else
    fprintf('[1/2] run_nominal_mc_matrix\n');
    mc_cfg = get_mc_preset(preset_name);
    mc_cfg.use_parfor = logical(use_parfor);
    mc_cfg.verbose    = true;
    fprintf('      N_jobs estimate = %d\n', mc_cfg.estimate_n_jobs);
    [records, summary] = run_nominal_mc_matrix(mc_cfg, cfg);
    fprintf('      done. success=%d / low_obs=%d / error=%d\n', ...
        summary.n_success, summary.n_low_obs, summary.n_error);
    ts_safe = strrep(strrep(summary.timestamp_iso, ':', ''), '-', '');
    records_path = fullfile(out_dir_mc, sprintf('records_%s.mat', ts_safe));
    save(records_path, 'records', 'summary', '-v7');
    fprintf('      records 已存: %s\n\n', records_path);
end

% ============================================================
% Step 2: 真实交付物链路 per-phase 验证 (κ_θ_real ≤ 1 = U(θ) 诚实)
% ============================================================
fprintf('[2/2] validate_nominal_deliverable (per_zpoint→per_feature_round per-phase)\n');
[verdict, detail] = validate_nominal_deliverable(records, cfg, struct('verbose', true));

fprintf('================================================================\n');
if verdict.pass
    fprintf('  Nominal 验收: PASS\n  %s\n', verdict.reason);
    fprintf('  → 交付物 U(θ) 诚实(覆盖真实跨相位散布); 算法层验证完成, 可进 Task 6(σ_model).\n');
else
    fprintf('  Nominal 验收: FAIL\n  %s\n', verdict.reason);
    fprintf('  → 交付物 U(θ) 低估: 查 per_feature_round 权重(改对称) / 补 σ_model.\n');
end
fprintf('  总耗时: %.1f min\n', toc(t_total)/60);
fprintf('================================================================\n\n');

% ASCII summary
ts = datestr(now, 'yyyymmddTHHMMSS');
summary_path = fullfile(out_dir_mc, sprintf('validate_summary_%s.txt', ts));
local_write_summary(summary_path, preset_name, verdict, detail);
fprintf('summary 已写: %s\n', summary_path);

if isstruct(summary), summary.verdict = verdict; end

if nargout == 0 && ~verdict.pass
    error('run_nominal_validation:fail', '%s', verdict.reason);
end

end


% =========================================================================
function y = local_iif(c, a, b)
if c, y = a; else, y = b; end
end


function local_write_summary(path, preset, verdict, detail)
fid = fopen(path, 'w');
if fid < 0, error('run_nominal_validation:io', '无法打开 %s', path); end
fprintf(fid, 'Nominal MC 验收 (§6 真实交付物链路)\n');
fprintf(fid, '====================================\n');
fprintf(fid, 'preset            : %s\n', preset);
fprintf(fid, 'pass              : %d\n', verdict.pass);
fprintf(fid, 'worst_kappa_real  : %.3f  (gate ≤ %.2f)\n', verdict.worst_kappa_real, verdict.kappa_real_max);
fprintf(fid, 'reason            : %s\n\n', verdict.reason);
fprintf(fid, 'per-pattern (κθ_real=std(θ̂)/mean(交付物U_kx); ≤1 即 U 诚实):\n');
fprintf(fid, '  %-4s %2s %5s %5s %10s %10s %10s %8s %8s\n', ...
    'pat','ax','nOK','nFail','std_theta','mean_U','bias','chi2','κθ_real');
for k = 1:numel(verdict.per_pattern)
    p = verdict.per_pattern(k);
    fprintf(fid, '  %-4s %2s %5d %5d %10.4f %10.4f %+10.4f %8.1f %8.2f\n', ...
        p.pattern, p.axis, p.n_ok, p.n_fail, p.std_theta_mrad, p.mean_U_mrad, ...
        p.bias_mrad, p.mean_chi2_red, p.kappa_real);
end
fprintf(fid, '\n注: chi2≫1 是 pixel-locking 偶 bias 进残差所致, 已被交付物 √chi2 缩放计入 U (E13).\n');
fclose(fid);
end
