function result = run_sigma_model_probe(probe_cfg, cfg)
% run_sigma_model_probe  (Task 6) 通过真实交付物链路度量各 stress/z-误差项的 θ σ_model
%
% 思路: 同一组 ray(连续相位, noise=0) 先跑 baseline(无扰动) 得 θ̂ 基线, 再逐个 scenario
% 注入扰动(只进仿真, 拟合不知情)重跑, 用 validate_nominal_deliverable 的真实链路
% (per_zpoint→per_feature_round) 取每 ray 的 θ̂(mrad)。则:
%   σ_model_systematic = mean_rays(θ̂_scenario) - mean_rays(θ̂_baseline)   (系统偏移)
%   σ_model_scatter    = std_rays(θ̂_scenario)  - std_rays(θ̂_baseline)    (散布抬升)
% 二者按物理性质择一为该项 σ_model(Type-B): 偶/常数扰动多走 systematic, 随机 z-jitter
% 多走 scatter。noise=0 → θ̂ 跨 ray 的散布纯来自相位 pixel-locking(偶, E13), 其均值
% ≈真实系统项, 故 baseline 均值≈0、scenario 均值=该扰动引入的伪 θ。
%
% 用法:
%   pc = struct('patterns',{{'A3'}}, 'n_rays',12, 'z_mm',[-1.5 -0.5 0 0.5 1.5]);
%   result = run_sigma_model_probe(pc, cfg_default());
%
% probe_cfg 字段(均可选, 有默认):
%   .patterns   cell, 默认 {'A3'}
%   .n_rays     每 pattern 的 ray(相位) 数, 默认 12
%   .z_mm       z 栅格, 默认 [-1.5 -0.5 0 0.5 1.5]
%   .seed_base  默认 20260601
%   .scenarios  scenario struct array (见下); 默认 = 内置(对应用户测量装置规格)
%
% scenario struct 字段:
%   .name    char
%   .stress  struct(传 build_stress_params; 空=无), 同一 target/台 施于所有 ray
%   .zmode   'none'|'offset'|'scale'|'jitter'
%   .zval    z 误差幅值(mm): offset=常数偏移; scale=相对 ε(z_err=ε·z); jitter=±zval 均匀
%   .zseed   jitter 用确定性种子
%
% 输出 result: .baseline(per pattern/axis 的 θ̂ 统计), .rows(每 scenario×pattern×axis 的
%   d_bias_mrad / d_std_mrad), 并打印对照表。

if nargin < 2 || isempty(cfg), cfg = cfg_default(); end
if nargin < 1 || isempty(probe_cfg), probe_cfg = struct(); end
pc = local_defaults(probe_cfg);

% --- 构造 baseline jobs (noise=0, 连续相位, 单帧) ---
mc_cfg = struct('patterns',{pc.patterns}, 'z_mm',pc.z_mm, 'sigma_noise_DN',0, ...
    'phase_mode','continuous', 'n_seeds',uint32(pc.n_rays), 'n_frames',uint32(1), ...
    'seed_base',uint32(pc.seed_base));
jobs0 = build_mc_jobs(mc_cfg);
fprintf('[σ_model probe] patterns={%s} n_rays=%d z=%d点 → %d fits/scenario, %d scenario\n', ...
    strjoin(pc.patterns,','), pc.n_rays, numel(pc.z_mm), numel(jobs0), numel(pc.scenarios)+1);

% --- baseline ---
base_stat = local_run_and_theta(jobs0, cfg, '(baseline)');
result.baseline = base_stat;

% --- 各 scenario ---
result.rows = struct('scenario',{},'pattern',{},'axis',{}, ...
    'bias_mrad',{},'std_mrad',{},'d_bias_mrad',{},'d_std_mrad',{});
fprintf('\n  %-18s %-4s %-2s | %11s %10s | %12s %11s\n', ...
    'scenario','pat','ax','bias_mrad','std_mrad','Δbias(σ_mdl)','Δstd');
fprintf('  %s\n', repmat('-',1,78));
for is = 1:numel(pc.scenarios)
    sc = pc.scenarios(is);
    jobs_s = local_inject(jobs0, sc, cfg);
    stat = local_run_and_theta(jobs_s, cfg, sc.name);
    for ip = 1:numel(stat)
        b = local_match(base_stat, stat(ip).pattern, stat(ip).axis);
        db = stat(ip).bias - b.bias;  ds = stat(ip).std - b.std;
        result.rows(end+1) = struct('scenario',sc.name,'pattern',stat(ip).pattern, ...
            'axis',stat(ip).axis,'bias_mrad',stat(ip).bias,'std_mrad',stat(ip).std, ...
            'd_bias_mrad',db,'d_std_mrad',ds); %#ok<AGROW>
        fprintf('  %-18s %-4s %-2s | %11.5f %10.5f | %+12.5f %+11.5f\n', ...
            sc.name, stat(ip).pattern, stat(ip).axis, stat(ip).bias, stat(ip).std, db, ds);
    end
end
fprintf('  %s\n', repmat('-',1,78));
fprintf('  baseline (无扰动) θ̂:\n');
for ip = 1:numel(base_stat)
    fprintf('    %-4s %-2s  bias=%+.5f  std=%.5f mrad\n', ...
        base_stat(ip).pattern, base_stat(ip).axis, base_stat(ip).bias, base_stat(ip).std);
end

end


% =========================================================================
function pc = local_defaults(pc)
if ~isfield(pc,'patterns')||isempty(pc.patterns), pc.patterns = {'A3'}; end
if ~isfield(pc,'n_rays')||isempty(pc.n_rays),     pc.n_rays = 12; end
if ~isfield(pc,'z_mm')||isempty(pc.z_mm),         pc.z_mm = [-1.5 -0.5 0 0.5 1.5]; end
if ~isfield(pc,'seed_base')||isempty(pc.seed_base), pc.seed_base = 20260601; end
if ~isfield(pc,'scenarios')||isempty(pc.scenarios)
    % 内置 scenario: 对应用户测量装置规格 (靶标线缝公差 ±0.5μm, Z 定位 ±10μm, 余 0)
    mk = @(nm,st,zm,zv,zs) struct('name',nm,'stress',st,'zmode',zm,'zval',zv,'zseed',zs);
    pc.scenarios = [ ...
        mk('z_offset_+10um',  [],                                  'offset', 0.010,     0); ...
        mk('z_jitter_pm10um', [],                                  'jitter', 0.010,     7); ...
        mk('z_scale_10um@1.5',[],                                  'scale',  0.010/1.5, 0); ...
        mk('target_tol_0.5um',struct('geom_radial_scale_err',[]),  'none',   0,         0); ...
        mk('runout_0.01pix/mm',struct('runout_u_pix_per_mm',0.01), 'none',   0,         0)  ...
    ];
    % 前 4 项为**偶/对称**源(预期 θ̂≈0); runout 为**奇**源探针自检: 应得 θ̂_u≈sens·0.01,
    % 验证探针能检出 σ_model, 并定出 runout→θ 灵敏度(将来代入真实 runout 规格)。
    % target_tol 的相对缩放在 local_inject 内按 pattern 半径换算(0.5μm/最大半径)
end
end


% =========================================================================
function jobs = local_inject(jobs, sc, cfg)
% 把 scenario 扰动写进每个 job (.stress / .z_err_mm)
has_stress = isfield(sc,'stress') && ~isempty(sc.stress) && isstruct(sc.stress);
for k = 1:numel(jobs)
    if has_stress
        st = sc.stress;
        % target_tol: geom_radial_scale_err 留空 → 按本 job pattern 的最大半径把 0.5μm 换成相对量
        if isfield(st,'geom_radial_scale_err') && isempty(st.geom_radial_scale_err)
            spec = build_feature_spec(jobs(k).pattern, cfg);
            Rmax_um = local_pattern_radius_um(spec);
            st.geom_radial_scale_err = 0.5 / Rmax_um;   % ±0.5μm 线缝公差 → 相对(对称)
        end
        jobs(k).stress = st;
    end
    switch sc.zmode
        case 'none'
            % 无 z 误差
        case 'offset'
            jobs(k).z_err_mm = sc.zval;
        case 'scale'
            jobs(k).z_err_mm = sc.zval * jobs(k).z_mm;
        case 'jitter'
            jobs(k).z_err_mm = local_zjitter(jobs(k).ray_idx, jobs(k).z_idx, sc.zval, sc.zseed);
        otherwise
            error('run_sigma_model_probe:bad_zmode', 'zmode=%s', sc.zmode);
    end
end
end


function dz = local_zjitter(ray, zidx, amp, seed)
% 确定性伪随机 ±amp (每 (ray,z) 固定, 不触 rng; 同一物理扫描的定位误差是定值)
s = double(seed)*1.0 + 1000.0*double(ray) + double(zidx);
r = mod(sin(s*12.9898) * 43758.5453, 1);   % hash → [0,1)
dz = (2*r - 1) * amp;
end


function R = local_pattern_radius_um(spec)
switch spec.type
    case 'concentric', R = max(spec.R_um_arr);
    case 'crosshair',  R = spec.length_um / 2;
    otherwise, R = 50;
end
end


% =========================================================================
function stat = local_run_and_theta(jobs, cfg, tag) %#ok<INUSD>
% 跑全部 job → records → 每 ray 用**无权最小二乘斜率** k=slope(u_fit vs z_commanded),
% θ̂_mrad = sens·k (sens=cfg.p_um_per_pix, image 模式, 与 per_feature_round 同口径;
% "1 μm/mm = 1 mrad")。无权斜率在 noise=0 稳健(per_feature_round 的 σ 加权在零噪声
% 退化为 NaN); 点估计与 WLS-等权一致, 正是 σ_model 系统项所需。
% 输出每 pattern/axis: bias=mean_rays(θ̂)(系统项), std=std_rays(θ̂)(相位/噪声散布)。
records = run_single_mc_fit(jobs(1), cfg);
records = repmat(records, numel(jobs), 1);
for k = 2:numel(jobs)
    records(k) = run_single_mc_fit(jobs(k), cfg);
end
sens = cfg.p_um_per_pix;
pats = unique({records.pattern});
stat = struct('pattern',{},'axis',{},'bias',{},'std',{});
for ip = 1:numel(pats)
    rr = records(strcmp({records.pattern}, pats{ip}));
    rays = unique(double([rr.ray_idx]));  rays = rays(rays > 0);
    txr = []; tyr = [];
    for r = rays(:).'
        g  = rr(double([rr.ray_idx]) == r);
        z  = [g.z_mm];  u = [g.u_fit_pix];  v = [g.v_fit_pix];
        ok = logical([g.success]) & isfinite(u) & isfinite(v);
        if sum(ok) < 2, continue; end
        txr(end+1) = sens * local_slope(z(ok), u(ok)); %#ok<AGROW>
        tyr(end+1) = sens * local_slope(z(ok), v(ok)); %#ok<AGROW>
    end
    stat(end+1) = struct('pattern',pats{ip},'axis','u', ...
        'bias',local_mean(txr),'std',local_std(txr)); %#ok<AGROW>
    stat(end+1) = struct('pattern',pats{ip},'axis','v', ...
        'bias',local_mean(tyr),'std',local_std(tyr)); %#ok<AGROW>
end
end


function k = local_slope(z, y)
z = z(:); y = y(:); zc = z - mean(z); d = sum(zc.^2);
if d <= 0, k = NaN; else, k = sum(zc .* (y - mean(y))) / d; end
end
function m = local_mean(x), if isempty(x), m = NaN; else, m = mean(x); end, end
function s = local_std(x),  if numel(x) < 2, s = NaN; else, s = std(x); end, end


function m = local_match(stat, pat, ax)
for i = 1:numel(stat)
    if strcmp(stat(i).pattern,pat) && strcmp(stat(i).axis,ax), m = stat(i); return; end
end
m = struct('pattern',pat,'axis',ax,'bias',0,'std',0);
end
