function res = demo_crosstalk_single_pair(target_name, neighbor_name, output_dir_base)
% demo_crosstalk_single_pair - 单对 (target, neighbor) 串扰扫 z 的快速 demo
%
% 比 demo_crosstalk_pair_sweep 轻量, 用于先期验证算法和理解输出.
%
% 输入:
%   target_name        char, 'A1'..'A4', 'B1'..'B5'
%   neighbor_name      char
%   output_dir_base    char (可选, 默认 'output')
%
% 输出:
%   res                run_pair_crosstalk 返回 struct

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));
    addpath(fullfile(proj_root, 'viz'));

    if nargin < 1, target_name   = 'A2'; end
    if nargin < 2, neighbor_name = 'A1'; end
    if nargin < 3, output_dir_base = 'output'; end

    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg);  assert(ok, msg);

    out_dir = ensure_output_dir(output_dir_base, 'crosstalk_single');

    z_list = cfg.z_nominal_mm;
    opts = struct( ...
        'seed',            uint32(cfg.run_seed), ...
        'sigma_noise_DN',  cfg.sim_default_sigma_noise_DN, ...
        'verbose',         true);

    fprintf('Crosstalk single pair: target=%s, neighbor=%s\n', target_name, neighbor_name);
    res = run_pair_crosstalk(target_name, neighbor_name, z_list, cfg, opts);

    if isfinite(res.z_crosstalk_mm)
        fprintf('  z_crosstalk = %.3f mm (bias > %.3f pix)\n', ...
                res.z_crosstalk_mm, res.threshold_pix);
    else
        fprintf('  no crosstalk found in scan range; max bias = %.3f pix < %.3f\n', ...
                max(res.bias_pix), res.threshold_pix);
    end

    plot_crosstalk_curves(res, out_dir);
    fprintf('  curve PNG: %s/ct_%s_with_%s.png\n', out_dir, target_name, neighbor_name);
end
