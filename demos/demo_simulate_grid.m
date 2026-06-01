function demo_simulate_grid(output_dir_base, z_list_mm, opts)
% demo_simulate_grid - 3×3 九宫格真实排列, 在焦 + 离焦图像
%
% 按 cfg.grid_layout_3x3 把 9 个特征 (A1 B1 A2 / B2 B3 B4 / A3 B5 A4) 摆在
% 1 mm 中心间距的网格上, 渲染到单张大 patch 并在多个 z 仿真.
%
% 输出:
%   <out>/sim_grid/grid_z<+/-X.X>mm.png   每个 z 一张 12-bit→8-bit 缩略
%   <out>/sim_grid/overview.png           所有 z 并排
%   <out>/sim_grid/layout_truth.png       几何真值 (无 PSF, 无噪) 参照
%
% 输入:
%   output_dir_base   char (可选), 默认 'output'
%   z_list_mm         [1xNz] z 扫描点 (可选), 默认 [0, 0.5, 1.5] mm
%   opts              struct (可选):
%     .window_size_pix    默认 1280 (容纳 ±400 pix 网格 + ±200 pix A1 + PSF 边缘)
%     .sim_oversample     默认 cfg.sim_oversample (=10). 设为 4 可降低 ~6× 内存
%                         (canvas 14080²→5120²); 几何精度足够仅用于"看图"
%     .sigma_noise_DN     默认 cfg.sim_default_sigma_noise_DN
%     .bg_DN              默认 cfg.sim_default_bg_DN
%     .seed               uint32, 默认 cfg.run_seed
%
% 内存提示: 默认 N_pix=1280, oversample=10 → canvas 12800² = 1.3 GB 中间张量.
% 内存不足时, 设 opts.sim_oversample = 4 (仍清晰可辨).

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1 || isempty(output_dir_base), output_dir_base = 'output'; end
    if nargin < 2 || isempty(z_list_mm),       z_list_mm = [0, 0.5, 1.5]; end
    if nargin < 3, opts = struct(); end

    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg);  assert(ok, msg);

    if isfield(opts, 'sim_oversample') && ~isempty(opts.sim_oversample)
        cfg.sim_oversample = opts.sim_oversample;
        % sim_sub_pix_um 必须同步缩放, 保持 物理 = px × oversample × sub_pix_um
        cfg.sim_sub_pix_um = cfg.p_um_per_pix / cfg.sim_oversample;
    end
    if ~isfield(opts, 'window_size_pix'),  opts.window_size_pix = 1280; end
    if ~isfield(opts, 'sigma_noise_DN'),   opts.sigma_noise_DN  = cfg.sim_default_sigma_noise_DN; end
    if ~isfield(opts, 'bg_DN'),            opts.bg_DN           = cfg.sim_default_bg_DN; end
    if ~isfield(opts, 'seed'),             opts.seed            = cfg.run_seed; end

    N_pix = opts.window_size_pix;
    out_dir = ensure_output_dir(output_dir_base, 'sim_grid');

    % ---- 构造 3×3 复合 spec ----
    grid_info = build_grid_layout(cfg);   % 9 元素, 每个含 .name, .du_um, .dv_um
    subfeatures = cell(1, 9);
    for k = 1:9
        sf = build_feature_spec(grid_info(k).name, cfg);
        sf.du_um = grid_info(k).du_um;
        sf.dv_um = grid_info(k).dv_um;
        subfeatures{k} = sf;
    end
    composite = struct('type', 'composite', ...
                       'subfeatures', {subfeatures}, ...
                       'name', '3x3_grid');

    u_c = N_pix / 2 + 0.5;
    v_c = N_pix / 2 + 0.5;

    fprintf('demo_simulate_grid: window=%d, oversample=%d, z_list=[%s] mm\n', ...
            N_pix, cfg.sim_oversample, num2str(z_list_mm));
    fprintf('  layout (row=v↓, col=u→):\n');
    for r = 1:3
        fprintf('    %s   %s   %s\n', cfg.grid_layout_3x3{r,1}, ...
                cfg.grid_layout_3x3{r,2}, cfg.grid_layout_3x3{r,3});
    end

    % ---- 几何真值参照 (无 PSF, 无噪) ----
    params_truth = make_params(u_c, v_c, 0, opts.bg_DN, 0, N_pix, uint32(0));
    cfg_noPSF = cfg;
    cfg_noPSF.psf_airy_sigma_factor       = 0;
    cfg_noPSF.psf_geom_disk_to_sigma_factor = 0;
    patch_truth = simulate_feature_patch(composite, params_truth, cfg_noPSF);
    imwrite(uint8(patch_truth.I_DN / 16), fullfile(out_dir, 'layout_truth.png'));

    % ---- 各 z 仿真 ----
    Nz = numel(z_list_mm);
    patches = cell(1, Nz);
    for k = 1:Nz
        z = z_list_mm(k);
        params = make_params(u_c, v_c, z, opts.bg_DN, opts.sigma_noise_DN, ...
                             N_pix, uint32(opts.seed + k));
        t0 = tic;
        patch = simulate_feature_patch(composite, params, cfg);
        elapsed = toc(t0);

        fname = sprintf('grid_z%+.1fmm.png', z);
        imwrite(uint8(patch.I_DN / 16), fullfile(out_dir, fname));
        patches{k} = patch;

        fprintf('  z=%+5.2f mm: σ_PSF=%5.2f pix, sim=%.1fs, saved %s\n', ...
                z, patch.psf_sigma_used_pix, elapsed, fname);
    end

    % ---- overview 拼图 ----
    fig = figure('Visible', 'off', 'Position', [100, 100, 360*(Nz+1), 360]);
    subplot(1, Nz+1, 1);
    imshow(patch_truth.I_DN, [0, 4095]);
    title('geometry truth (no PSF, no noise)');

    for k = 1:Nz
        subplot(1, Nz+1, k+1);
        imshow(patches{k}.I_DN, [0, 4095]);
        title(sprintf('z = %+.1f mm\n\\sigma_{PSF} = %.2f pix', ...
                      z_list_mm(k), patches{k}.psf_sigma_used_pix));
    end
    saveas(fig, fullfile(out_dir, 'overview.png'));
    close(fig);

    fprintf('demo_simulate_grid: done. Outputs in %s\n', out_dir);
end


function p = make_params(u, v, z, bg, noise, N, seed)
    p = struct( ...
        'u_true_pix',           u, ...
        'v_true_pix',           v, ...
        'z_defocus_mm',         z, ...
        'bg_DN',                bg, ...
        'bg_tilt_u_DN_per_pix', 0, ...
        'bg_tilt_v_DN_per_pix', 0, ...
        'sigma_noise_DN',       noise, ...
        'window_size_pix',      N, ...
        'seed',                 seed);
end
