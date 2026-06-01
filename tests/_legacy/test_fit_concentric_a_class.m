function test_fit_concentric_a_class(test_output_dir_base)
% test_fit_concentric_a_class
% 验证 fit_concentric_center 对 A1/A2/A3 在 z=0 无噪条件下都能高精度恢复中心.
%
% A4 半径太小, 在 p=2.5 μm/pix 下最小环 R1=3.9μm=1.56pix, 拟合困难; 此 v0.1
% 仅验证 A1/A2/A3 能恢复中心. A4 留待 v0.2 优化.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    out_dir = ensure_output_dir(test_output_dir_base, 'fit_concentric_a_class');

    cfg = cfg_default();

    for ax = {'A1', 'A2', 'A3'}
        spec = build_feature_spec(ax{1}, cfg);

        if strcmp(ax{1}, 'A1')
            N_pix = 720;
        else
            N_pix = 512;
        end
        u_true = N_pix/2 + 0.5 + 0.3;
        v_true = N_pix/2 + 0.5 - 0.7;

        params = struct( ...
            'u_true_pix',           u_true, ...
            'v_true_pix',           v_true, ...
            'z_defocus_mm',         0, ...
            'bg_DN',                2500, ...
            'bg_tilt_u_DN_per_pix', 0, ...
            'bg_tilt_v_DN_per_pix', 0, ...
            'sigma_noise_DN',       0, ...
            'window_size_pix',      N_pix, ...
            'seed',                 uint32(20260523));
        patch = simulate_feature_patch(spec, params, cfg);

        result = fit_concentric_center(patch.I_DN, ...
                    round(u_true), round(v_true), spec.R_um_arr, cfg, 0);

        assert(result.qc_pass, ...
            sprintf('%s: qc_pass=false, reason=%s', ax{1}, result.qc_reason));

        % 各 Ax 几何下 R5/R6 间距不同, n_rings 期望阈值分级:
        % A1 (R5-R6 gap = 3.12 pix): 7 环全可检
        % A2 (gap = 1.56 pix): 6-7 环
        % A3 (gap = 0.76 pix < paired_min_gap): R5/R6 unresolved, n_rings ≥ 5
        switch ax{1}
            case 'A1', min_rings = 6;
            case 'A2', min_rings = 6;
            case 'A3', min_rings = 5;
            otherwise, min_rings = 4;
        end
        assert(result.n_rings_detected >= min_rings, ...
            sprintf('%s: only %d rings detected, expected >= %d', ...
                    ax{1}, result.n_rings_detected, min_rings));

        err_u = abs(result.u_c_pix - u_true);
        err_v = abs(result.v_c_pix - v_true);
        assert(err_u < 0.05 && err_v < 0.05, ...
            sprintf('%s: center error u=%.4f v=%.4f, expected < 0.05 pix', ...
                    ax{1}, err_u, err_v));

        fprintf('  %s_z0_noiseless   passed (u_err=%.4f, v_err=%.4f, n_rings=%d)\n', ...
                ax{1}, err_u, err_v, result.n_rings_detected);
    end

    fprintf('All A-class fit tests passed. Artifacts in %s\n', out_dir);
end
