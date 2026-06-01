function recs = run_characterization_suite(opts)
% run_characterization_suite  过夜表征套件 —— 一键跑全部有价值的精度/可信度测试。
%
% 每步独立 try/catch (一步崩不影响其余) + 计时 + 增量落盘 + 全程 diary 日志。
% 跑完早上看 output/characterization/<ts>/{diary.txt, results.mat, summary.txt}。
%
% 用法 (本机 MATLAB; 走真实 simulate→fit, 全套约 2–5 小时, 含 4500-fit MC):
%   run_characterization_suite();                          % 全套
%   run_characterization_suite(struct('skip_nominal',true));  % 跳过最重的 4500-fit MC (省 ~1h)
%   run_characterization_suite(struct('quick',true));         % 快速版 (窄 z + 不含全 z pattern 扫 + 不含 nominal)
%
% 输出 recs: struct array (name/status/elapsed_s/out/err), 同步存 results.mat。

if nargin < 1, opts = struct(); end
skip_nominal = (isfield(opts,'skip_nominal') && opts.skip_nominal) || ...
               (isfield(opts,'quick') && opts.quick);
quick = isfield(opts,'quick') && opts.quick;

ts = datestr(now, 'yyyymmdd_HHMMSS');
outdir = fullfile('output', 'characterization', ts);
if ~exist(outdir, 'dir'), mkdir(outdir); end
diary(fullfile(outdir, 'diary.txt'));
fprintf('================ 表征套件 %s ================\n', ts);
fprintf('输出目录: %s\n', outdir);
fprintf('选项: skip_nominal=%d  quick=%d\n', skip_nominal, quick);

cfg  = cfg_default();
all9  = {'A1','A2','A3','A4','B1','B2','B3','B4','B5'};
small = {'A3','A4','B1','B3','B5'};          % legacy 在大离焦吃力的小特征 (要 template 救?)
znar  = -0.5:0.5:0.5;                        % 窄 z (小特征也能工作)
zful  = cfg.z_nominal_mm;                    % ±1.5 全程

% ---- 任务清单 {名称, 函数句柄} (按价值排序, 先跑关键的) ----
jobs = {};
jobs(end+1,:) = {'回归 code_test (19 项)', @() code_test(false)};
jobs(end+1,:) = {'精度vs pattern · legacy · 窄z(±0.5)', @() run_precision_scan('pattern', struct('patterns',{all9},'z_list',znar,'verbose',true))};
if ~quick
    jobs(end+1,:) = {'精度vs pattern · legacy · 全z(±1.5)', @() run_precision_scan('pattern', struct('patterns',{all9},'z_list',zful,'verbose',true))};
end
jobs(end+1,:) = {'对比 legacy-vs-模板 · 小特征 · ±1.5', @() run_precision_compare('pattern', struct('patterns',{small},'z_list',zful,'verbose',true))};
jobs(end+1,:) = {'精度vs z · A2', @() run_precision_scan('z', struct('pattern','A2','verbose',true))};
jobs(end+1,:) = {'精度vs z · A3', @() run_precision_scan('z', struct('pattern','A3','verbose',true))};
jobs(end+1,:) = {'精度vs z · B3', @() run_precision_scan('z', struct('pattern','B3','verbose',true))};
jobs(end+1,:) = {'精度vs N_frame · A2', @() run_precision_scan('nframe', struct('pattern','A2','nframe_list',[5 10 20 50 100],'verbose',true))};
jobs(end+1,:) = {'零远心度伪斜率 QC', @() run_zero_telecentric_bias_sweep(cfg, struct('verbose',true))};
if ~skip_nominal
    jobs(end+1,:) = {'Nominal 验证 κ_θ_real (4500 fits)', @() run_nominal_validation('small')};
end

% ---- 顺序跑, 每步 try/catch + 增量保存 ----
n = size(jobs,1);
recs = repmat(struct('name','','status','','elapsed_s',NaN,'out',[],'err',''), n, 1);
for i = 1:n
    name = jobs{i,1}; fn = jobs{i,2};
    fprintf('\n--------[%d/%d] %s --------\n', i, n, name);
    t0 = tic;
    recs(i).name = name; recs(i).status = 'OK';
    try
        recs(i).out = fn();
    catch ME
        recs(i).status = 'ERROR';
        recs(i).err = sprintf('%s: %s', ME.identifier, ME.message);
        fprintf('  !! ERROR: %s\n', recs(i).err);
    end
    recs(i).elapsed_s = toc(t0);
    fprintf('  → [%s] 用时 %.1f s\n', recs(i).status, recs(i).elapsed_s);
    try, save(fullfile(outdir,'results.mat'), 'recs'); catch, end   % 增量落盘
end

% ---- 汇总 ----
fprintf('\n================ 汇总 ================\n');
fid = fopen(fullfile(outdir,'summary.txt'), 'w');
for i = 1:n
    line = sprintf('[%-5s] %-42s %7.1fs  %s', recs(i).status, recs(i).name, recs(i).elapsed_s, recs(i).err);
    fprintf('  %s\n', line);
    if fid > 0, fprintf(fid, '%s\n', line); end
end
total = sum([recs.elapsed_s]);
fprintf('  ---- 总用时 %.1f 分钟 ----\n', total/60);
if fid > 0, fprintf(fid, '总用时 %.1f 分钟\n', total/60); fclose(fid); end
fprintf('结果已存: %s\n', outdir);
diary off;
end
