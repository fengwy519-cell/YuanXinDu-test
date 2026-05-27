function mc_cfg = get_mc_preset(preset_name)
% get_mc_preset  (Task 5A) 返回 nominal Monte Carlo 矩阵预设
%
% 用法:
%   mc_cfg = get_mc_preset('small');   % 默认, 1,350 fits, MATLAB+parfor ~15min
%   mc_cfg = get_mc_preset('full');    % 13,500 fits, MATLAB+parfor ~3h
%   mc_cfg = get_mc_preset('smoke');   % 2 fits, 仅 harness 烟测 (Octave)
%   mc_cfg = get_mc_preset('custom');  % 空骨架, 调用方自填
%
% 输出 mc_cfg 字段 (与 run_nominal_mc_matrix 输入一致):
%   .preset_name        char, 透传
%   .patterns           cell, 例 {'A3','A4','B3'}
%   .z_mm               double 向量, 例 [-1.5 -0.5 0 0.5 1.5]
%   .sigma_noise_DN     double 向量, 例 [0 10 20]
%   .phases_pix         double 向量, 亚像素相位偏移 (0..1), 例 [0.25 0.5 0.75]
%   .n_seeds            scalar uint32, 每 (pattern,z,noise,phase) 的种子数
%   .seed_base          scalar uint32, 种子起点 (确定性复现)
%   .use_parfor         logical, true → parfor (MATLAB 推荐) / false → for
%   .verbose            logical
%   .save_per_fit_csv   logical, 是否同步写 CSV (Task 5B 用)
%   .estimate_n_jobs    自动派生, n_patterns*n_z*n_noise*n_phase*n_seed
%
% 规模对照:
%   preset       n_jobs   MATLAB+parfor   MATLAB 单核   Octave smoke
%   smoke        2        N/A             ~30s          ~60s
%   small        1,350    ~15min          ~1h           不建议
%   full         13,500   ~2-3h           ~18h          不建议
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
    'phases_pix',       [0.25, 0.50, 0.75], ...
    'n_seeds',          uint32(30), ...
    'seed_base',        uint32(20260527), ...
    'use_parfor',       false, ...
    'verbose',          true, ...
    'save_per_fit_csv', false);

switch lower(preset_name)
    case 'smoke'
        % 最小烟测: 1 pattern × 1 z × 1 noise × 1 phase × 2 seeds = 2 fits.
        % 用 A4 (最小 pattern, 外环半径 25 pix) z=0 σ=0, fit 窗口 ~45 pix.
        % 配合调用方对 cfg.sim_default_window_pix 降至 ~64 一同使用,
        % Octave 上单 fit ≈ 10s, 整测试 < 60s; 主要确认 harness 字段
        % + 流水线不崩.
        mc_cfg.patterns       = {'A4'};
        mc_cfg.z_mm           = 0;
        mc_cfg.sigma_noise_DN = 0;
        mc_cfg.phases_pix     = 0.5;
        mc_cfg.n_seeds        = uint32(2);
        mc_cfg.use_parfor     = false;
        mc_cfg.verbose        = false;

    case 'small'
        % 默认: 3 pattern × 5 z × 1 noise × 3 phase × 30 seeds = 1,350 fits.
        % 仅保留 noise = 20 DN (现实工况); 0/10 noise 留给 full.
        mc_cfg.sigma_noise_DN = 20;
        mc_cfg.n_seeds        = uint32(30);

    case 'full'
        % HANDOFF §6.2 第一版 matrix: 3 × 5 × 3 × 3 × 100 = 13,500.
        mc_cfg.sigma_noise_DN = [0, 10, 20];
        mc_cfg.n_seeds        = uint32(100);

    case 'custom'
        % 默认骨架, 留给调用方手动覆盖各字段.
        % 不做改动.

    otherwise
        error('get_mc_preset:bad_preset', ...
            'preset_name=%s 不在 {smoke, small, full, custom}', preset_name);
end

mc_cfg.estimate_n_jobs = numel(mc_cfg.patterns) ...
                       * numel(mc_cfg.z_mm) ...
                       * numel(mc_cfg.sigma_noise_DN) ...
                       * numel(mc_cfg.phases_pix) ...
                       * double(mc_cfg.n_seeds);

end
