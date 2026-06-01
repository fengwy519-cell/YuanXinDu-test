function out = probe_phase_systematic(records_path)
% probe_phase_systematic  诊断 κ_θ 巨大(5-21)的来源: even-z bias×噪声权重投影 vs 真 odd-z 相位偏置
%
% 用法 (MATLAB/Octave 项目根目录):
%   probe_phase_systematic('output/mc_nominal/records_<时间戳>.mat')
%
% 背景: run_nominal_validation('small') 给出 κ_θ=5-21 (远超 E5 修复后预期的 ~1)。E5 已确认修好
% (合成纯噪声 κ_θ→1)，故残留巨大 κ_θ 是真实信号。但远心度斜率只由质心轨迹的 ODD-in-z 分量
% 决定；PSF 偶对称 ⟹ 无噪声 bias 应 EVEN-in-z ⟹ 真斜率≈0。则 u_alg 大有两种可能:
%   (a) even bias × 噪声权重(umu ~47% 噪声)投影成假斜率 → 改对称权重可消 (可约估计器问题);
%   (b) 真 odd-z 相位相关偏置 → 不可约 (真 σ_model)。
%
% 本脚本对每条 ray 帧平均出 ubar(z), 再用三种权重算斜率, 并做 even/odd 分解:
%   - ualg_umu : 当前 1/umu² 权重 (复现 task5 报告值)
%   - ualg_ols : 均匀(OLS)权重 = 对称 → even bias 不投影, 斜率=odd 分量斜率
%   - ualg_sym : 1/σ̄(|z|)² 池化对称平滑权重 (低噪声、对称)
%   - kth_OLS  : std(OLS斜率)/mean(OLS解析SE)  ← 关键判据
%       ≈1 ⟹ odd-z 纯噪声 (bias 偶对称, κ_θ 巨大是 umu 权重假象, 可换对称权重消除)
%       ≫1 ⟹ 真 odd-z 相位相关偏置 (真 σ_model)
%   - odd/flr  : odd 分量 rms / 噪声底(umu/√2): ≈1 odd 纯噪声; ≫1 odd 有系统结构
%
% 不重新拟合 — 纯算术跑在已存 records 上, 秒级。禁 inv (QR+左除)。

% ---- 路径 ----
this = mfilename('fullpath');
if isempty(this), root = pwd; else, root = fileparts(fileparts(this)); end addpath(genpath(fullfile(root, 'solve'))); addpath(genpath(fullfile(root, 'simulate'))); addpath(genpath(fullfile(root, 'reliability')));

assert(ischar(records_path) || (isstring(records_path) && isscalar(records_path)), ...
    'probe_phase_systematic:bad_path', 'records_path 须 char/string');
records_path = char(records_path);
assert(exist(records_path, 'file') == 2, ...
    'probe_phase_systematic:no_file', 'records 文件不存在: %s', records_path);

S = load(records_path, 'records');
recs = S.records;
cfg = cfg_default();
sens = cfg.p_um_per_pix;
pats = unique({recs.pattern});

fprintf('\n================================================================\n');
fprintf('  probe_phase_systematic: κ_θ 来源诊断 (even-z×权重噪声 vs 真 odd-z)\n');
fprintf('================================================================\n');
fprintf('  records: %s  (%d recs)\n', records_path, numel(recs));
fprintf('  关键判据 kth_OLS: ≈1 ⟹ bias 偶对称(E6), κ_θ 巨大是 umu 权重投影假象(可约);\n');
fprintf('                    ≫1 ⟹ 真 odd-z 相位相关偏置 → 真 σ_model(不可约).\n\n');
fprintf('%-4s %2s %6s | %9s %9s %9s | %8s | %9s %9s %7s\n', ...
    'pat','ax','nrays','ualg_umu','ualg_ols','ualg_sym','kth_OLS','rms_odd','noiseFlr','odd/flr');
fprintf('--------------------------------------------------------------------------------------\n');

out = struct('pattern', {}, 'axis', {}, 'n_rays', {}, ...
    'u_alg_umu_mrad', {}, 'u_alg_ols_mrad', {}, 'u_alg_sym_mrad', {}, ...
    'kappa_theta_ols', {}, 'rms_odd_pix', {}, 'noise_floor_pix', {}, 'odd_over_floor', {});

for ip = 1:numel(pats)
    pat = pats{ip};
    m  = strcmp({recs.pattern}, pat) & [recs.success];
    rr = recs(m);
    if isempty(rr), continue; end
    rays = unique(double([rr.ray_idx]));  rays = rays(rays > 0);
    zc0  = unique([rr.z_mm]);  nz = numel(zc0);

    % 一遍收集 per-ray: ubar_u/v(z), umu_u/v(z), phase
    RY = struct('z', {}, 'ub_u', {}, 'ub_v', {}, 'um_u', {}, 'um_v', {}, 'ph', {});
    acc_u = zeros(nz,1); acc_v = zeros(nz,1); cnt = zeros(nz,1);
    for r = rays(:).'
        rs = rr(double([rr.ray_idx]) == r);
        zz = [rs.z_mm];  uz = unique(zz);
        if numel(uz) < nz, continue; end
        ub_u = zeros(nz,1); ub_v = zeros(nz,1);
        um_u = nan(nz,1);   um_v = nan(nz,1);
        for iz = 1:nz
            g = rs(zz == uz(iz));  n = numel(g);
            ub_u(iz) = mean([g.u_fit_pix]);  ub_v(iz) = mean([g.v_fit_pix]);
            if n >= 2
                um_u(iz) = std([g.u_fit_pix], 0) / sqrt(n);
                um_v(iz) = std([g.v_fit_pix], 0) / sqrt(n);
            end
        end
        e = struct('z', uz(:), 'ub_u', ub_u, 'ub_v', ub_v, ...
                   'um_u', um_u, 'um_v', um_v, 'ph', rs(1).phase_u_pix);
        RY(end+1) = e; %#ok<AGROW>
        gu = isfinite(um_u) & um_u > 0;
        acc_u(gu) = acc_u(gu) + um_u(gu);
        acc_v(gu) = acc_v(gu) + um_v(gu);
        cnt(gu)   = cnt(gu) + 1;
    end
    if isempty(RY), continue; end
    sig_sym_u = acc_u ./ max(1, cnt);     % 池化对称 per-z σ
    sig_sym_v = acc_v ./ max(1, cnt);
    z  = RY(1).z;  zc = z - mean(z);  Szz = sum(zc.^2);

    for ax = {'u','v'}
        a = ax{1};
        Kumu = []; Kols = []; Ksym = []; SEols = []; ROdd = []; RFlr = [];
        for k = 1:numel(RY)
            if strcmp(a,'u'), ub = RY(k).ub_u; um = RY(k).um_u; ssym = sig_sym_u;
            else,             ub = RY(k).ub_v; um = RY(k).um_v; ssym = sig_sym_v; end
            % OLS (均匀权重, 对称 → even bias 不投影)
            kols = local_wls_slope(z, ub, ones(nz,1));
            % umu 权重 (当前法)
            if all(isfinite(um) & um > 0), wun = 1 ./ um.^2; else, wun = ones(nz,1); end
            kumu = local_wls_slope(z, ub, wun);
            % 对称平滑权重
            ksym = local_wls_slope(z, ub, 1 ./ ssym.^2);
            % OLS 斜率的异方差 sandwich SE (用 um² 作真方差)
            v = um.^2;
            if all(isfinite(v) & v > 0)
                seols = sqrt(sum(zc.^2 .* v) / Szz^2);
            else
                seols = NaN;
            end
            % even/odd 分解
            od = local_odd_part(z, ub);
            Kumu(end+1)=kumu; Kols(end+1)=kols; Ksym(end+1)=ksym; %#ok<AGROW>
            SEols(end+1)=seols; %#ok<AGROW>
            ROdd(end+1)=sqrt(mean(od.^2)); %#ok<AGROW>
            RFlr(end+1)=sqrt(local_nanmean(um.^2)) / sqrt(2); %#ok<AGROW>
        end
        ua_umu = sens * std(Kumu);
        ua_ols = sens * std(Kols);
        ua_sym = sens * std(Ksym);
        kth_ols = std(Kols) / max(eps, local_nanmean(SEols));
        rmsodd  = mean(ROdd);
        flr     = local_nanmean(RFlr);
        fprintf('%-4s %2s %6d | %9.4f %9.4f %9.4f | %8.2f | %9.5f %9.5f %7.2f\n', ...
            pat, a, numel(Kols), ua_umu, ua_ols, ua_sym, kth_ols, ...
            rmsodd, flr, rmsodd/max(eps,flr));
        out(end+1) = struct('pattern',pat,'axis',a,'n_rays',numel(Kols), ...
            'u_alg_umu_mrad',ua_umu,'u_alg_ols_mrad',ua_ols,'u_alg_sym_mrad',ua_sym, ...
            'kappa_theta_ols',kth_ols,'rms_odd_pix',rmsodd,'noise_floor_pix',flr, ...
            'odd_over_floor',rmsodd/max(eps,flr)); %#ok<AGROW>
    end
end

fprintf('\n解读:\n');
fprintf('  ualg_umu = 当前(umu权重)跨相位 θ 散布(应≈task5 报告); ualg_ols/sym = 对称权重下散布.\n');
fprintf('  → 若 ualg_ols ≪ ualg_umu: even bias×umu噪声投影 主导 (可约: 改对称/平滑权重).\n');
fprintf('  → 若 ualg_ols ≈ ualg_umu: 真 odd-z 系统 (不可约).\n');
fprintf('  kth_OLS = std(OLS斜率)/mean(OLS解析SE): ≈1 ⟹ odd 纯噪声(bias偶对称); ≫1 ⟹ 真 odd-z 系统.\n');
fprintf('  odd/flr = odd分量rms / 噪声底(umu/√2): ≈1 odd 纯噪声; ≫1 odd 有系统结构.\n');
fprintf('================================================================\n\n');

% 落盘 (output/probe, 一般 gitignore)
outdir = fullfile(root, 'output', 'probe');
if exist(outdir, 'dir') ~= 7, mkdir(outdir); end
ts = datestr(now, 'yyyymmddTHHMMSS');
try, save(fullfile(outdir, sprintf('probe_phase_systematic_%s.mat', ts)), 'out'); catch, end

end


% =========================================================================
function k = local_wls_slope(z, y, w)
% WLS 斜率 (QR + 左除, 禁 inv)
z = z(:); y = y(:); w = w(:);
g = isfinite(z) & isfinite(y) & isfinite(w) & (w > 0);
z = z(g); y = y(g); w = w(g);
if numel(z) < 2 || numel(unique(z)) < 2, k = NaN; return; end
sw = sqrt(w);
X = [ones(numel(z),1), z] .* [sw, sw];
yw = y .* sw;
[Q, R] = qr(X, 0);
if size(R,1) < 2 || rcond(R) < 1e-14, k = NaN; return; end
b = R \ (Q' * yw);
k = b(2);
end


function od = local_odd_part(z, u)
% 质心轨迹的 odd-in-z 分量 od(z) = (u(z) - u(-z))/2; z=0 → 0. 斜率只由 od 决定.
z = z(:); u = u(:);
od = zeros(numel(z), 1);
for i = 1:numel(z)
    j = find(abs(z + z(i)) < 1e-9, 1);
    if isempty(j), od(i) = 0; else, od(i) = (u(i) - u(j)) / 2; end
end
end


function m = local_nanmean(x)
x = x(isfinite(x));
if isempty(x), m = NaN; else, m = mean(x); end
end
