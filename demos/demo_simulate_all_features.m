function demo_simulate_all_features(output_dir_base)
% demo_simulate_all_features - 全部 9 种特征 (A1..A4, B1..B5) z=0 静态总览
%
% 验证 render_concentric_circles / render_crosshair 各分支的几何正确性.
% 输出: <output>/sim_all_features/<name>_z0.png 与 overview.png

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, output_dir_base = 'output'; end
    cfg = cfg_default();
    out_dir = ensure_output_dir(output_dir_base, 'sim_all_features');

    feat_names = {'A1', 'A2', 'A3', 'A4', 'B1', 'B2', 'B3', 'B4', 'B5'};

    fig = figure('Visible', 'off', 'Position', [50, 50, 1500, 1500]);
    for k = 1:numel(feat_names)
        nm = feat_names{k};
        spec = build_feature_spec(nm, cfg);

        % A1 需要更大窗口 (R7=500μm=200pix), 别的也用 512
        if strcmp(nm, 'A1')
            N_pix = 720;   % A1 直径 400 pix + margin
        else
            N_pix = 512;
        end

        params = struct( ...
            'u_true_pix',           N_pix/2 + 0.5, ...
            'v_true_pix',           N_pix/2 + 0.5, ...
            'z_defocus_mm',         0, ...
            'bg_DN',                cfg.sim_default_bg_DN, ...
            'bg_tilt_u_DN_per_pix', 0, ...
            'bg_tilt_v_DN_per_pix', 0, ...
            'sigma_noise_DN',       cfg.sim_default_sigma_noise_DN, ...
            'window_size_pix',      N_pix, ...
            'seed',                 uint32(2026 + k));

        patch = simulate_feature_patch(spec, params, cfg);

        imwrite(uint8(patch.I_DN / 16), fullfile(out_dir, sprintf('%s_z0.png', nm)));

        subplot(3, 3, k);
        imshow(patch.I_DN, [0, 4095]);
        title(sprintf('%s (z=0, %dx%d)', nm, N_pix, N_pix));
    end
    saveas(fig, fullfile(out_dir, 'overview.png'));
    close(fig);

    fprintf('demo_simulate_all_features: outputs in %s\n', out_dir);
end
