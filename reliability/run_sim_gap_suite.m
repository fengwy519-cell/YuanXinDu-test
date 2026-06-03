function recs = run_sim_gap_suite(opts)
% run_sim_gap_suite  三项最高优先仿真补测 一键脚本 (T0 / T1.3 / T2.4)
%
%   ① 噪声扫描   σ_θ / U vs σ_noise ∈ {5,10,20,40,80} DN   —— 补"只测了 20DN"
%   ② 近规格 θ 恢复  注入 θ ∈ {0,0.05,0.10,0.15,0.20}, 看 bias=θ̂−θ 与线性 —— 补"护带判定在 0.20 附近"
%   ③ 多 seed 误差棒  同条件 n_seeds 个实现, 给 θ̂/σθ/bias 的 均值±SE  —— 给现有单次数字加置信区间
%
% 默认在 A2(legacy) 与 A3(模板) 上做(各档的代表)。每步 try/catch + 计时 + 增量 save + diary。
% **与 B2/B4 对比相互独立**, 可同时/先后跑。① ② 串行较慢; ③ 用 parfor。
%
% 用法 (MATLAB+parfor, 项目根目录):
%   run_sim_gap_suite();                      % 默认全套
%   run_sim_gap_suite(struct('n_seeds',20));  % 误差棒用更多 seed
%   run_sim_gap_suite(struct('patterns_extra',{{'B5'}}));  % (可选) 额外 pattern 也跑 ①②③
%
% 结果存 output/sim_gap/<ts>/{diary.txt, results.mat, summary.txt}。

if nargin<1, opts=struct(); end
nseed = getf(opts,'n_seeds',12);

ts = datestr(now,'yyyymmdd_HHMMSS'); outdir = fullfile('output','sim_gap',ts);
if ~exist(outdir,'dir'), mkdir(outdir); end
diary(fullfile(outdir,'diary.txt'));
fprintf('================ 仿真补测套件 %s ================\n输出: %s\n', ts, outdir);

cfg  = cfg_default();
cfgL = cfg; cfgL.estimator_mode = 'legacy';
cfgT = cfg; cfgT.estimator_mode = 'template_primary'; cfgT.template_primary_patterns = {'A2','A3','B5'};

% (pattern, cfg, 标签) 三元组: A2 走 legacy, A3 走模板
units = {'A2', cfgL, 'A2(legacy)'; 'A3', cfgT, 'A3(模板)'};
if isfield(opts,'patterns_extra')
    for k=1:numel(opts.patterns_extra)
        units(end+1,:) = {opts.patterns_extra{k}, cfgT, [opts.patterns_extra{k} '(模板)']}; %#ok<AGROW>
    end
end

jobs = {};
% ⓪ 补 B2/B4 能力表两格 (legacy vs 模板); 默认含, opts.include_b2b4=false 可关
if ~(isfield(opts,'include_b2b4') && ~opts.include_b2b4)
    jobs(end+1,:) = {'⓪ B2/B4 legacy-vs-模板', @() run_precision_compare('pattern', struct('patterns',{{'B2','B4'}},'z_list',-1.5:0.5:1.5,'verbose',true))}; %#ok<AGROW>
end
for u=1:size(units,1)
    p=units{u,1}; c=units{u,2}; tag=units{u,3};
    jobs(end+1,:) = {['① 噪声扫描 ' tag], @() run_precision_scan('noise', struct('pattern',p,'cfg',c,'verbose',true))}; %#ok<AGROW>
end
for u=1:size(units,1)
    p=units{u,1}; c=units{u,2}; tag=units{u,3};
    jobs(end+1,:) = {['② θ恢复 ' tag],    @() run_precision_scan('theta', struct('pattern',p,'cfg',c,'verbose',true))}; %#ok<AGROW>
end
for u=1:size(units,1)
    p=units{u,1}; c=units{u,2}; tag=units{u,3};
    jobs(end+1,:) = {['③ 误差棒 ' tag],    @() run_precision_repeat(p, c, struct('n_seeds',nseed))}; %#ok<AGROW>
end

n = size(jobs,1);
recs = repmat(struct('name','','status','','elapsed_s',NaN,'out',[],'err',''), n, 1);
for i=1:n
    fprintf('\n--------[%d/%d] %s --------\n', i, n, jobs{i,1});
    t0=tic; recs(i).name=jobs{i,1}; recs(i).status='OK';
    try
        recs(i).out = jobs{i,2}();
    catch ME
        recs(i).status='ERROR'; recs(i).err=sprintf('%s: %s',ME.identifier,ME.message);
        fprintf('  !! ERROR: %s\n', recs(i).err);
    end
    recs(i).elapsed_s=toc(t0); fprintf('  → [%s] %.1fs\n', recs(i).status, recs(i).elapsed_s);
    try, save(fullfile(outdir,'results.mat'),'recs'); catch, end
end

fprintf('\n================ 汇总 ================\n');
fid=fopen(fullfile(outdir,'summary.txt'),'w');
for i=1:n
    ln=sprintf('[%-5s] %-26s %7.1fs  %s', recs(i).status, recs(i).name, recs(i).elapsed_s, recs(i).err);
    fprintf('  %s\n', ln); if fid>0, fprintf(fid,'%s\n',ln); end
end
if fid>0, fclose(fid); end
fprintf('结果存: %s\n', outdir); diary off;
end

function v = getf(s,f,d), if isfield(s,f)&&~isempty(s.(f)), v=s.(f); else, v=d; end, end
