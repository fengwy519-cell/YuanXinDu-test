function [records, summary] = run_nominal_mc_matrix(mc_cfg, cfg)
% run_nominal_mc_matrix  (Task 5A) Nominal Monte Carlo 主驱动
%
% 跑 (pattern × z × noise × phase × seed) 矩阵, 每 cell 跑 n_seeds 次拟合,
% 收集 e_u/e_v 及 sigma_used 等分量到扁平 records struct array.
% 不在本函数里做 coverage 统计 / LUT 写出 — 那是 Task 5B/5C.
%
% 用法:
%   mc_cfg = get_mc_preset('small');             % 1,350 fits
%   cfg = cfg_default();
%   [records, summary] = run_nominal_mc_matrix(mc_cfg, cfg);
%
%   mc_cfg = get_mc_preset('smoke');             % 2 fits (烟测)
%   records = run_nominal_mc_matrix(mc_cfg, cfg);
%
% 输入:
%   mc_cfg  get_mc_preset 输出 (字段见其文档).
%           特殊字段:
%             .use_parfor    true → parfor (需 MATLAB Parallel Computing Toolbox)
%             .verbose       true → 每 5% 打印进度
%             .seed_base     uint32, 种子起点
%   cfg     项目 cfg (cfg_default).
%
% 输出:
%   records  struct array [N_jobs × 1], 字段见 run_single_mc_fit 文档.
%   summary  struct:
%     .preset_name           char
%     .n_jobs                uint32
%     .n_success             uint32
%     .n_low_obs             uint32
%     .n_error               uint32
%     .total_elapsed_s       double
%     .per_fit_mean_s        double
%     .per_fit_max_s         double
%     .mc_cfg_snapshot       透传输入
%     .cfg_snapshot          cfg (压缩: 仅保留 MC 相关字段)
%     .timestamp_iso         ISO8601 字符串
%     .records_field_names   cell, 用于下游 schema 校验
%
% 设计:
%   - parfor-safe: 每 job 都是独立 run_single_mc_fit, 不共享状态.
%   - 进度打印控制总输出量: small preset 27 行, full preset 21 行 (每 5%).
%   - 失败的 fit 也写入 records (record.error_id ≠ ''), 不抛出, 不退出循环.
%     这样 Task 5B 可以统计 error_rate 进 coverage table.

if nargin < 2 || isempty(cfg)
    cfg = cfg_default();
end

% 输入校验 (Task 5E Step A: phases_pix 不再是矩阵维度, 改 per-ray 连续 phase)
required = {'patterns','z_mm','sigma_noise_DN','n_seeds','seed_base'};
for k = 1:numel(required)
    assert(isfield(mc_cfg, required{k}), ...
        'run_nominal_mc_matrix:missing_field', 'mc_cfg.%s 缺失', required{k});
end
if ~isfield(mc_cfg, 'use_parfor'), mc_cfg.use_parfor = false; end
if ~isfield(mc_cfg, 'verbose'),    mc_cfg.verbose    = true;  end
if ~isfield(mc_cfg, 'preset_name'), mc_cfg.preset_name = 'custom'; end

% Job 列表
jobs = build_mc_jobs(mc_cfg);
N = numel(jobs);

if mc_cfg.verbose
    fprintf('\n========================================\n');
    fprintf('  Nominal MC matrix (preset = %s)\n', mc_cfg.preset_name);
    fprintf('  N_jobs = %d\n', N);
    fprintf('  patterns = %s\n', local_join(mc_cfg.patterns, ','));
    fprintf('  z_mm     = %s\n', mat2str(mc_cfg.z_mm(:)'));
    fprintf('  sigma_DN = %s\n', mat2str(mc_cfg.sigma_noise_DN(:)'));
    pm = 'continuous'; if isfield(mc_cfg, 'phase_mode'), pm = char(mc_cfg.phase_mode); end
    fprintf('  phase    = %s (per-ray 连续, z 内层 ray)\n', pm);
    fprintf('  n_seeds(rays) = %d  seed_base = %u\n', mc_cfg.n_seeds, mc_cfg.seed_base);
    fprintf('  use_parfor = %d\n', logical(mc_cfg.use_parfor));
    fprintf('========================================\n');
end

t0 = tic;
records = repmat(make_mc_record_template(jobs(1)), N, 1);

% 进度报点 (~ 5%, 至少 1 个)
report_stride = max(1, floor(N / 20));

if mc_cfg.use_parfor
    % parfor: 静默 (没法精确进度) — 直接跑完.
    parfor k = 1:N
        records(k) = run_single_mc_fit(jobs(k), cfg);
    end
else
    for k = 1:N
        records(k) = run_single_mc_fit(jobs(k), cfg);
        if mc_cfg.verbose && (mod(k, report_stride) == 0 || k == N)
            n_ok  = sum([records(1:k).success]);
            n_err = sum_nonempty_id(records(1:k));
            elapsed = toc(t0);
            eta = elapsed * (N - k) / max(1, k);
            fprintf('  [%5d / %5d]  ok=%-5d err=%-3d  elapsed=%6.1fs  ETA=%6.1fs\n', ...
                k, N, n_ok, n_err, elapsed, eta);
        end
    end
end

total_s = toc(t0);

% 汇总
elapsed_arr = [records.elapsed_s];
elapsed_arr = elapsed_arr(isfinite(elapsed_arr));
summary = struct( ...
    'preset_name',       char(mc_cfg.preset_name), ...
    'n_jobs',            uint32(N), ...
    'n_success',         uint32(sum([records.success])), ...
    'n_low_obs',         uint32(sum([records.low_observability])), ...
    'n_error',           uint32(sum_nonempty_id(records)), ...
    'total_elapsed_s',   total_s, ...
    'per_fit_mean_s',    safe_mean(elapsed_arr), ...
    'per_fit_max_s',     safe_max(elapsed_arr), ...
    'mc_cfg_snapshot',   mc_cfg, ...
    'cfg_snapshot',      local_cfg_snapshot(cfg), ...
    'timestamp_iso',     local_iso_now(), ...
    'records_field_names', {fieldnames(records(1))});

if mc_cfg.verbose
    fprintf('----------------------------------------\n');
    fprintf('  done: %d success / %d low_obs / %d error\n', ...
        summary.n_success, summary.n_low_obs, summary.n_error);
    fprintf('  total = %.1fs  (mean %.2fs/fit, max %.2fs/fit)\n', ...
        total_s, summary.per_fit_mean_s, summary.per_fit_max_s);
    fprintf('========================================\n\n');
end

end


% =========================================================================
function s = local_join(c, sep)
if isempty(c), s = ''; return; end
s = c{1};
for k = 2:numel(c)
    s = [s, sep, c{k}]; %#ok<AGROW>
end
end


function snap = local_cfg_snapshot(cfg)
% 只保留 MC 关心的几个字段, 避免 .mat / report 文件膨胀.
keep = {'p_um_per_pix', 'sim_oversample', 'sim_default_window_pix', ...
        'sim_default_bg_DN', 'psf_airy_sigma_factor', ...
        'psf_geom_disk_to_sigma_factor', 'sigma_floor_pix', ...
        'template_default_kappa', 'template_default_sigma_mc_floor_pix', ...
        'template_default_sigma_model_pix', 'template_uncertainty_mode'};
snap = struct();
for k = 1:numel(keep)
    if isfield(cfg, keep{k})
        snap.(keep{k}) = cfg.(keep{k});
    end
end
end


function ts = local_iso_now()
% ISO8601-ish 时间戳, 不依赖 datetime 工具箱.
c = clock;
ts = sprintf('%04d-%02d-%02dT%02d:%02d:%02d', ...
    c(1), c(2), c(3), c(4), c(5), floor(c(6)));
end


function n = sum_nonempty_id(records)
n = 0;
for k = 1:numel(records)
    if ~isempty(records(k).error_id)
        n = n + 1;
    end
end
end


function m = safe_mean(x)
if isempty(x), m = NaN; else, m = mean(x); end
end


function m = safe_max(x)
if isempty(x), m = NaN; else, m = max(x); end
end
