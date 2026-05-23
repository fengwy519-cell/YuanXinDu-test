function summary = demo_crosstalk_pair_sweep(output_dir_base, opts)
% demo_crosstalk_pair_sweep - 36 对 (A1..A4, B1..B5) 全组合串扰扫 z
%
% 对九宫格 9 个特征两两组合 (36 对), 仿真 target 单图案 vs target+neighbor
% 偏置 1 mm 的成对图案, 在 cfg.z_nominal_mm 上扫描. 记录每对的 z_crosstalk
% 阈值并汇总成表.
%
% 输入:
%   output_dir_base   char (可选, 默认 'output'), 输出根目录
%   opts              struct (可选):
%     .features       {1xN} cell, 限定参与的特征名 (默认 9 个全跑)
%     .z_mm_list      [1xNz] z 扫描点 (默认 cfg.z_nominal_mm)
%     .window_size_pix double (默认 1024)
%     .sigma_noise_DN  double (默认 cfg.sim_default_sigma_noise_DN)
%     .verbose         logical (默认 true)
%     .neighbor_dir_um [2] 邻居偏置方向 (默认 [grid_pitch_um, 0])
%
% 输出 summary struct:
%   .pairs              {Np} cell, 每元素是 run_pair_crosstalk 输出 res
%   .table              [Np x 4] table-like struct array:
%                         .target, .neighbor, .z_crosstalk_mm,
%                         .max_bias_pix
%   .csv_path           char, 摘要 CSV 路径
%   .png_dir            char, 单对 PNG 输出目录
%
% 注意: 默认 36 对 × 7 z 点 × 2 仿真(iso+pair) = 504 仿真+拟合, 单核约
%       10-30 分钟. 减小 z_mm_list 长度或限定 features 可显著加速.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));
    addpath(fullfile(proj_root, 'viz'));

    if nargin < 1 || isempty(output_dir_base), output_dir_base = 'output'; end
    if nargin < 2, opts = struct(); end

    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg);
    assert(ok, msg);

    all_features = {'A1', 'A2', 'A3', 'A4', 'B1', 'B2', 'B3', 'B4', 'B5'};
    if isfield(opts, 'features') && ~isempty(opts.features)
        feat_list = opts.features;
    else
        feat_list = all_features;
    end

    if ~isfield(opts, 'z_mm_list') || isempty(opts.z_mm_list)
        opts.z_mm_list = cfg.z_nominal_mm;
    end
    if ~isfield(opts, 'window_size_pix'), opts.window_size_pix = 1024; end
    if ~isfield(opts, 'sigma_noise_DN'),  opts.sigma_noise_DN = cfg.sim_default_sigma_noise_DN; end
    if ~isfield(opts, 'verbose'),         opts.verbose = true; end
    if ~isfield(opts, 'neighbor_dir_um'), opts.neighbor_dir_um = [cfg.grid_pitch_um, 0]; end

    out_dir = ensure_output_dir(output_dir_base, 'crosstalk_sweep');
    png_dir = ensure_output_dir(out_dir, 'curves');

    Nf = numel(feat_list);
    Np = Nf * (Nf - 1) / 2;

    summary.pairs = cell(1, Np);
    summary.table = repmat(struct('target', '', 'neighbor', '', ...
                                  'z_crosstalk_mm', NaN, ...
                                  'max_bias_pix',   NaN), 1, Np);

    pair_idx = 0;
    for ii = 1:Nf-1
        for jj = ii+1:Nf
            pair_idx = pair_idx + 1;
            tgt = feat_list{ii};
            nbr = feat_list{jj};

            if opts.verbose
                fprintf('\n[%d/%d] crosstalk: target=%s, neighbor=%s\n', ...
                        pair_idx, Np, tgt, nbr);
            end

            opts_pair = struct( ...
                'window_size_pix',  opts.window_size_pix, ...
                'seed',             uint32(cfg.run_seed + pair_idx * 101), ...
                'neighbor_dir_um',  opts.neighbor_dir_um, ...
                'bg_DN',            cfg.sim_default_bg_DN, ...
                'sigma_noise_DN',   opts.sigma_noise_DN, ...
                'verbose',          opts.verbose);

            res = run_pair_crosstalk(tgt, nbr, opts.z_mm_list, cfg, opts_pair);

            summary.pairs{pair_idx}                  = res;
            summary.table(pair_idx).target           = tgt;
            summary.table(pair_idx).neighbor         = nbr;
            summary.table(pair_idx).z_crosstalk_mm   = res.z_crosstalk_mm;
            summary.table(pair_idx).max_bias_pix     = max(res.bias_pix);

            % 单对绘图
            try
                plot_crosstalk_curves(res, png_dir);
            catch err
                warning('plot_crosstalk_curves failed for %s/%s: %s', ...
                        tgt, nbr, err.message);
            end
        end
    end

    % 摘要 CSV
    csv_path = fullfile(out_dir, 'crosstalk_summary.csv');
    fid = fopen(csv_path, 'w');
    if fid > 0
        fprintf(fid, 'target,neighbor,z_crosstalk_mm,max_bias_pix\n');
        for k = 1:Np
            t  = summary.table(k);
            if isnan(t.z_crosstalk_mm)
                zc_str = '';
            else
                zc_str = sprintf('%.3f', t.z_crosstalk_mm);
            end
            fprintf(fid, '%s,%s,%s,%.4f\n', t.target, t.neighbor, zc_str, t.max_bias_pix);
        end
        fclose(fid);
    end

    summary.csv_path = csv_path;
    summary.png_dir  = png_dir;

    if opts.verbose
        fprintf('\nSweep complete. Pairs: %d\n', Np);
        fprintf('CSV: %s\n', csv_path);
        fprintf('PNGs: %s\n', png_dir);
    end
end
