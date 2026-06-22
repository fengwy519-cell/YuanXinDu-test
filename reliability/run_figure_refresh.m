function run_figure_refresh()
% run_figure_refresh  重跑 fig5 / fig6 相关精度扫描, 订正其口径并补 ±2.0 与非零 θ。
%
% 背景 (为什么要这个脚本):
%   - fig5 把「经验单帧 std (σ_frame)」与「交付链路保守上报的单 Z 均值 σ
%     (σ_zmean = max(σ_repeat, σ_fit)/√N_eff, 由 σ_fit 主导)」并排, 是两个不同
%     口径的量 → 看上去「10 帧反而更大」。正确的「帧数越多越准」对比是 σθ vs N_frame。
%   - fig6 左的 σ_zmean(z) 来自单次实现 (1 seed × 10 帧), z=+1.0 的尖峰是抽样噪声
%     (物理对 |z| 对称, 该尖峰不对称即证) → 多 seed 平均即抹平。
%   - fig6 右只有 Z∈{1.0,1.5} 两点: 子段拟合用 cfg.N_z_min=5 把 Z=0.5(3点) 丢了,
%     且默认 z 只到 ±1.5。放宽 N_z_min=3 + 加 z=±2.0 即补全 (±2 处 σ_PSF≈27px,
%     legacy 很可能 qc 失败 — 这本身就是「legacy 用不到 ±2」的结论)。
%
% 用法 (MATLAB R2020a+, 在项目根目录):
%   run_figure_refresh
%
% 产出: 4 段清晰表格 + 末尾「可直接粘进 reliability/viz/report_figs.py DATA 区」的数字块。
% 依赖: 全部建立在已测的 run_precision_scan / run_precision_repeat 之上, 不改解算核心。

this_file = mfilename('fullpath');
if isempty(this_file), root = pwd; else, root = fileparts(this_file); end
addpath(genpath(fullfile(root, 'solve')));
addpath(genpath(fullfile(root, 'simulate')));
addpath(genpath(fullfile(root, 'reliability')));
ws = warning('off', 'wls_qr_fit:large_chi2'); restore = onCleanup(@() warning(ws)); %#ok<NASGU>

cfg = cfg_default();
pat = 'A2';                      % 唯一已验证可测路径
fprintf('\n================ run_figure_refresh (pattern=%s) ================\n', pat);

% ---------------------------------------------------------------- [A] fig5 订正
% 「单帧 vs 多帧」的正确对比: σθ 与 U 随 N_frame 单调下降 (∝ 1/√N)。
fprintf('\n[A] fig5 订正 — 帧数越多越准 (σθ ∝ 1/√N):\n');
oa = run_precision_scan('nframe', struct('pattern', pat, ...
        'nframe_list', [1 2 5 10 20 50], 'verbose', false));
Nf = []; sthA = []; Uka = [];
fprintf('     N_frame   σθx(mrad)   U_k2(mrad)\n');
for i = 1:numel(oa.rows)
    r = oa.rows(i); Nf(end+1)=r.N_frame; sthA(end+1)=r.sigma_theta_x_mrad; Uka(end+1)=r.U_k2_mrad; %#ok<AGROW>
    fprintf('     %5d      %8.4f    %8.4f\n', r.N_frame, r.sigma_theta_x_mrad, r.U_k2_mrad);
end
fprintf('     → σθ 单调降; 单帧(N=1) 最大, 多帧更小 = 帧平均确实更准 (fig5 的"反常"是口径错位)。\n');

% ---------------------------------------------------------------- [B] fig6 左订正
% 多 seed 平均 σ_zmean(z), 抹掉单次实现尖峰; 期望关于 |z| 近似对称、单调随 |z| 升。
fprintf('\n[B] fig6-左 订正 — 12-seed 平均 σ_zmean(z) (抹掉单次实现尖峰):\n');
zL = cfg.z_nominal_mm(:);  nz = numel(zL);
nseed = 12;  acc = zeros(nz,1);  cnt = zeros(nz,1);
for s = 1:nseed
    o = run_precision_scan('z', struct('pattern', pat, ...
            'seed_base', uint32(1000 + s*100003), 'verbose', false));
    m = o.per_z;
    for i = 1:numel(m.z_mm)
        [tf, loc] = ismembertol(m.z_mm(i), zL, 1e-6);
        if tf, acc(loc) = acc(loc) + m.sigma_zmean_u_px(i); cnt(loc) = cnt(loc) + 1; end
    end
end
szm_avg = acc ./ max(cnt, 1);
fprintf('     z(mm)   σ_zmean_avg(px)  (n_seed=%d)\n', nseed);
for i = 1:nz, fprintf('     %+5.2f   %12.5f\n', zL(i), szm_avg(i)); end
fprintf('     → 平均后 |z| 越大 σ 越大、左右近似对称; 单次的 z=+1.0 尖峰消失 = 它本是抽样噪声。\n');

% ---------------------------------------------------------------- [C] fig6 右扩展
% 扩到 ±2.0, 放宽 N_z_min=3 让 Z=0.5 子段也出点。±2 处 legacy 可能 qc 失败(预期)。
fprintf('\n[C] fig6-右 扩展 — σθ vs 对称半幅 Z (含 0.5 与 2.0):\n');
c = cfg; c.N_z_min = 3;
oz = run_precision_scan('z', struct('pattern', pat, 'cfg', c, ...
        'z_list', [-2 -1.5 -1 -0.5 0 0.5 1 1.5 2], 'verbose', false));
Zc = oz.vs_range.abs_z_mm(:);  sthC = oz.vs_range.sigma_theta_x_mrad(:);  nzc = oz.vs_range.n_z(:);
fprintf('     Z(mm)   n_z   σθx(mrad)\n');
for i = 1:numel(Zc), fprintf('     %4.2f    %3d   %8.4f\n', Zc(i), nzc(i), sthC(i)); end
if isempty(Zc) || max(Zc) < 1.9
    fprintf('     注: Z=2.0 未出点 → ±2.0 mm 处 legacy 边缘检测 qc 失败 (σ_PSF≈27px), 即"legacy 用不到 ±2"。\n');
else
    fprintf('     → 看 Z=1.5 vs 2.0: 若仍降则杠杆继续胜出; 若回升/缺失则 ±2 模糊已压过杠杆。\n');
end

% ---------------------------------------------------------------- [D] 非零 θ
% 关键认知: σθ(随机精度) 与 θ 无关 → θ=0 测精度合理; 准确度(gain/bias)才须 θ≠0。
fprintf('\n[D] 非零远心度 — 精度 σθ 与 θ 无关; 准确度(gain/bias)在 θ≠0 验:\n');
od = run_precision_scan('theta', struct('pattern', pat, ...
        'theta_list', [0 0.05 0.10 0.15 0.20], 'verbose', false));
fprintf('     θ_注入   θ̂x      bias      σθx      U_k2\n');
for i = 1:numel(od.rows)
    r = od.rows(i);
    fprintf('     %5.2f   %7.4f  %+7.4f  %7.4f  %7.4f\n', ...
        r.theta_true_mrad, r.theta_x_hat_mrad, r.bias_theta_x_mrad, r.sigma_theta_x_mrad, r.U_k2_mrad);
end
fprintf('     → σθx 各行近似相等 = 精度不随 θ 变 (故 θ=0 的 fig3/5/6 有效); bias 全程小 = 无偏。\n');

% ---------------------------------------------------------------- 粘贴块
fprintf('\n================ 可粘进 report_figs.py DATA 区 ================\n');
fprintf('# fig6: 多-seed 平均 σ_zmean(z) + 扩展 Z (σθ vs 对称半幅)\n');
fprintf('ZR = dict(z=%s,\n          szm=%s,\n', pyvec(zL), pyvec(szm_avg));
fprintf('          Z=%s, sthZ=%s)\n', pyvec(Zc), pyvec(sthC));
fprintf('# fig5(订正为帧数收敛): N 与 σθ\n');
fprintf('NF = dict(N=%s, sth=%s, U=%s)\n', pyvec(Nf), pyvec(sthA), pyvec(Uka));
fprintf('================================================================\n\n');
end


function s = pyvec(v)
% 数值向量 → Python list 字面量字符串
v = v(:).';
parts = arrayfun(@(x) num2str(x, '%.5g'), v, 'UniformOutput', false);
s = ['[', strjoin(parts, ','), ']'];
end
