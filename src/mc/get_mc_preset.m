function mc_cfg = get_mc_preset(preset_name)
% get_mc_preset  (Task 5A; Task 5E Step A 重构) 返回 nominal Monte Carlo 矩阵预设
%
% 用法:
%   mc_cfg = get_mc_preset('small');   % 默认, 1,500 fits, MATLAB+parfor ~15min
%   mc_cfg = get_mc_preset('full');    % 13,500 fits, MATLAB+parfor ~3h
%   mc_cfg = get_mc_preset('smoke');   % 2 fits, 仅 harness 烟测 (Octave)
%   mc_cfg = get_mc_preset('custom');  % 空骨架, 调用方自填
%
% 输出 mc_cfg 字段 (与 run_nominal_mc_matrix / build_mc_jobs 输入一致):
%   .preset_name        char, 透传
%   .patterns           cell, 例 {'A3','A4','B3'}
%   .z_mm               double 向量, 例 [-1.5 -0.5 0 0.5 1.5]
%   .sigma_noise_DN     double 向量, 例 [0 10 20]
%   .phase_mode         char, 'continuous' (默认, per-ray 连续 phase) | 'fixed'
%   .fixed_phase_pix    double, phase_mode='fixed' 时常量 phase (默认 0.5)
%   .n_seeds            scalar uint32, 每 (pattern, noise) 的 **ray 数** (= 每 cell 样本数)
%   .seed_base          scalar uint32, 种子起点 (确定性复现)
%   .use_parfor         logical, true → parfor (MATLAB 推荐) / false → for
%   .verbose            logical
%   .save_per_fit_csv   logical, 是否同步写 CSV (Task 5B 用)
%   .estimate_n_jobs    自动派生, n_patterns * n_z * n_noise * n_seeds
%
% === Task 5E Step A 重构 (Path B) ===
%   原矩阵含离散 phase 维 {0.25,0.5,0.75} (人为三峰, 诊断 §4.4) — 已移除.
%   现 phase 为 per-ray 连续采样 (build_mc_jobs 用 seed 派生); n_seeds 即每
%   (pattern,noise) 的 ray 数, 一条 ray 跨所有 z 共享 phase (z 内层, zero-slope 方案 a).
%   每 (pattern,z) cell 样本数 = n_noise × n_seeds (small: 1×100=100, 原 90).
%
% 规模对照 (Step A 后):
%   preset       n_jobs   MATLAB+parfor   说明
%   smoke        2        N/A             1 pat × 1 z × 1 noise × 2 ray
%   small        1,500    ~15min          3 × 5 × 1(20DN) × 100 ray
%   full         13,500   ~2-3h           3 × 5 × 3 × 300 ray
%   (Octave 单线程 ~30-80s/fit, 不建议跑 small/full; 用 MATLAB+parfor.)
%
% 任何 preset 跑完后, 用 run_nominal_mc_matrix 的 records 进 Task 5B coverage
% 统计, 再进 Task 5C 写 template_uncertainty_lut.mat.

if nargin < 1 || isempty(preset_name)
    preset_name = 'small';
end
preset_name = char(preset_name);

mc_cfg = struct( ...
    'preset_name',      preset_name, ...
    'patterns',         {{'A3','A4','B3'}}, ...
    'z_mm',             [-1.5, -0.5, 0, 0.5, 1.5], ...
    'sigma_noise_DN',   [0, 10, 20], ...
    'phase_mode',       'continuous', ...
    'fixed_phase_pix',  0.5, ...
    'n_seeds',          uint32(100), ...
    'seed_base',        uint32(20260527), ...
    'use_parfor',       false, ...
    'verbose',          true, ...
    'save_per_fit_csv', false);

switch lower(preset_name)
    case 'smoke'
        % 最小烟测: 1 pattern × 1 z × 1 noise × 2 ray = 2 fits.
        % 用 A4 (最小 pattern) z=0 σ=0; 配合调用方把 cfg.sim_default_window_pix 降到
        % ~64 一同使用, Octave 上单 fit 快, 主要确认 harness 字段 + 流水线不崩.
        mc_cfg.patterns       = {'A4'};
        mc_cfg.z_mm           = 0;
        mc_cfg.sigma_noise_DN = 0;
        % smoke 固定 phase=0.5 (确定性 plumbing 测试; 连续 phase 逻辑由
        % test_mc_harness_smoke T3 单独验证, 不依赖 fit).
        mc_cfg.phase_mode     = 'fixed';
        mc_cfg.fixed_phase_pix = 0.5;
        mc_cfg.n_seeds        = uint32(2);
        mc_cfg.use_parfor     = false;
        mc_cfg.verbose        = false;

    case 'small'
        % 默认: 3 pattern × 5 z × 1 noise × 100 ray = 1,500 fits.
        % 仅保留 noise = 20 DN (现实工况); 0/10 noise 留给 full.
        mc_cfg.sigma_noise_DN = 20;
        mc_cfg.n_seeds        = uint32(100);

    case 'full'
        % 3 pattern × 5 z × 3 noise × 300 ray = 13,500 fits.
        mc_cfg.sigma_noise_DN = [0, 10, 20];
        mc_cfg.n_seeds        = uint32(300);

    case 'custom'
        % 默认骨架, 留给调用方手动覆盖各字段. 不做改动.

    otherwise
        error('get_mc_preset:bad_preset', ...
            'preset_name=%s 不在 {smoke, small, full, custom}', preset_name);
end

mc_cfg.estimate_n_jobs = numel(mc_cfg.patterns) ...
                       * numel(mc_cfg.z_mm) ...
                       * numel(mc_cfg.sigma_noise_DN) ...
                       * double(mc_cfg.n_seeds);

end
