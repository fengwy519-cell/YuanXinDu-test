function demo_simulate_A2(output_dir_base)
% demo_simulate_A2 - 生成 5 张演示图: z = -1.5, -0.5, 0, +0.5, +1.5 mm
%
% 演示离焦 PSF 对 A2 同心圆图像的影响.
% 输出:
%   <output_dir>/sim_demos/z_<+/-X.X>mm.png    单帧 8-bit 缩略 (uint8, I_DN/16)
%   <output_dir>/sim_demos/overview.png         5 张并排总览
%   <output_dir>/sim_demos/radial_profiles.png  各 z 横向 profile 对比
%
% 输入:
%   output_dir_base   char (可选), 默认 'output'

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));
    addpath(fullfile(proj_root, 'viz'));

    if nargin < 1, output_dir_base = 'output'; end
    output_dir = ensure_output_dir(output_dir_base, 'sim_demos');

    cfg = cfg_default();
    z_list_mm = [-1.5, -0.5, 0, 0.5, 1.5];

    %% (1) 总览图: 5 张 patch 子图
    fig1 = figure('Visible', 'off', 'Position', [100, 100, 1500, 350]);

    for k = 1:numel(z_list_mm)
        params = struct( ...
            'u_true_pix',           256.5, ...
            'v_true_pix',           256.5, ...
            'z_defocus_mm',         z_list_mm(k), ...
            'bg_DN',                2500, ...
            'bg_tilt_u_DN_per_pix', 0, ...
            'bg_tilt_v_DN_per_pix', 0, ...
            'sigma_noise_DN',       20, ...
            'window_size_pix',      512, ...
            'seed',                 uint32(2026 + k));

        patch = simulate_A2_patch(params, cfg);

        % 单帧 8-bit 存盘
        png_path = fullfile(output_dir, sprintf('z_%+.1fmm.png', z_list_mm(k)));
        imwrite(uint8(patch.I_DN / 16), png_path);

        % 子图
        figure(fig1);
        subplot(1, 5, k);
        imshow(patch.I_DN, [0, 4095]);
        title(sprintf('z=%+.1f mm\n\\sigma_{PSF}=%.2f pix', ...
                      z_list_mm(k), patch.psf_sigma_used_pix));
    end
    saveas(fig1, fullfile(output_dir, 'overview.png'));
    close(fig1);

    %% (2) 径向 profile 对比图 (无噪, 沿水平方向取一行)
    fig2 = figure('Visible', 'off');
    hold on;
    for k = 1:numel(z_list_mm)
        params = struct( ...
            'u_true_pix',           256.5, ...
            'v_true_pix',           256.5, ...
            'z_defocus_mm',         z_list_mm(k), ...
            'bg_DN',                2500, ...
            'bg_tilt_u_DN_per_pix', 0, ...
            'bg_tilt_v_DN_per_pix', 0, ...
            'sigma_noise_DN',       0, ...
            'window_size_pix',      512, ...
            'seed',                 uint32(0));

        patch = simulate_A2_patch(params, cfg);
        row = double(patch.I_DN(257, :));
        plot(1:512, row, 'DisplayName', sprintf('z=%+.1f mm', z_list_mm(k)));
    end
    xlabel('u [pix]');
    ylabel('DN');
    legend('Location', 'best');
    title('Horizontal profile through center (v=257)');
    grid on;
    saveas(fig2, fullfile(output_dir, 'radial_profiles.png'));
    close(fig2);

    fprintf('demo_simulate_A2: outputs in %s\n', output_dir);
    fprintf('  - z_*.png (5 frames)\n');
    fprintf('  - overview.png\n');
    fprintf('  - radial_profiles.png\n');
end
