function test_fit_A2_center_V0(output_dir_base)
% test_fit_A2_center_V0  V0 级验收: z=0 无噪声 无 tilt.
%
%   test_fit_A2_center_V0()
%   test_fit_A2_center_V0(output_dir_base)
%
% 验收标准 (背景文档 §10):
%   - 中心误差 max(|u_err|, |v_err|) < 0.005 pix
%   - n_rings_detected == 7
%   - qc_pass == true
%   - n_rings_paired_unresolved == 0
%
% 数值断言: n_repeats 次随机 (u_true, v_true) 抖动, 全部通过.
%
% v0.1.1, 2026-05-19.

    if nargin < 1
        output_dir_base = 'output/test_artifacts';
    end
    out_dir = ensure_output_dir(output_dir_base, 'test_fit_A2_center_V0');
    fprintf('[test_fit_A2_center_V0] output dir: %s\n', out_dir);

    % ---- 准备路径 ----
    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fullfile(pwd, '..', '..');
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    cfg = cfg_default();
    cfg.fit_window_pix = 512;

    n_repeats   = 8;            % 抖动样本数
    win_pix     = 512;
    center_nom  = (win_pix + 1) / 2;    % 256.5
    jitter_pix  = 0.4;          % 子像素抖动范围 [-0.4, +0.4]

    rng(uint32(20260519));      % 主测试随机种子 (与帧内 seed 隔离)
    du_list = (rand(n_repeats, 1) - 0.5) * 2 * jitter_pix;
    dv_list = (rand(n_repeats, 1) - 0.5) * 2 * jitter_pix;

    err_u_list = zeros(n_repeats, 1);
    err_v_list = zeros(n_repeats, 1);
    n_rings_list = zeros(n_repeats, 1);
    qc_pass_list = false(n_repeats, 1);

    err_threshold_pix = 0.005;

    for k = 1:n_repeats
        % ---- 仿真参数 ----
        params = struct();
        params.u_true_pix           = center_nom + du_list(k);
        params.v_true_pix           = center_nom + dv_list(k);
        params.z_defocus_mm         = 0;
        params.bg_DN                = 2500;
        params.bg_tilt_u_DN_per_pix = 0;
        params.bg_tilt_v_DN_per_pix = 0;
        params.sigma_noise_DN       = 0;             % V0 无噪声
        params.window_size_pix      = win_pix;
        params.seed                 = uint32(100000 + k);

        patch = make_synthetic_A2_for_test(params, cfg);

        % ---- 拟合 (初值用 nominal 中心, 不"作弊") ----
        result = fit_A2_center(patch.I_DN, center_nom, center_nom, cfg);

        err_u = result.u_c_pix - params.u_true_pix;
        err_v = result.v_c_pix - params.v_true_pix;

        err_u_list(k)    = err_u;
        err_v_list(k)    = err_v;
        n_rings_list(k)  = result.n_rings_detected;
        qc_pass_list(k)  = result.qc_pass;

        fprintf(['  [V0 rep %2d] u_true=%.4f v_true=%.4f  ', ...
                 'u_fit=%.4f v_fit=%.4f  err=(%.5f, %.5f) pix  ', ...
                 'n_rings=%d  qc=%d\n'], ...
                k, params.u_true_pix, params.v_true_pix, ...
                result.u_c_pix, result.v_c_pix, ...
                err_u, err_v, result.n_rings_detected, result.qc_pass);

        % ---- 单帧硬断言 ----
        assert(result.qc_pass, ...
            sprintf('V0[%d] qc fail: %s', k, result.qc_reason));
        assert(result.n_rings_detected == 7, ...
            sprintf('V0[%d] 应检出 7 环, 实际 %d', k, result.n_rings_detected));
        assert(result.n_rings_paired_unresolved == 0, ...
            sprintf('V0[%d] paired_unresolved 应为 0, 实际 %d', ...
                    k, result.n_rings_paired_unresolved));
        assert(abs(err_u) < err_threshold_pix, ...
            sprintf('V0[%d] |u_err|=%.5f >= %.3f', ...
                    k, abs(err_u), err_threshold_pix));
        assert(abs(err_v) < err_threshold_pix, ...
            sprintf('V0[%d] |v_err|=%.5f >= %.3f', ...
                    k, abs(err_v), err_threshold_pix));
    end

    % ---- 汇总统计 ----
    fprintf('\n[V0 summary]\n');
    fprintf('  n_repeats     = %d\n', n_repeats);
    fprintf('  mean(|u_err|) = %.5f pix\n', mean(abs(err_u_list)));
    fprintf('  max (|u_err|) = %.5f pix\n', max(abs(err_u_list)));
    fprintf('  mean(|v_err|) = %.5f pix\n', mean(abs(err_v_list)));
    fprintf('  max (|v_err|) = %.5f pix\n', max(abs(err_v_list)));
    fprintf('  阈值          = %.5f pix\n', err_threshold_pix);

    % ---- 保存数据供 audit ----
    save(fullfile(out_dir, 'V0_results.mat'), ...
        'err_u_list', 'err_v_list', 'n_rings_list', 'qc_pass_list', ...
        'du_list', 'dv_list', 'err_threshold_pix');

    fprintf('[test_fit_A2_center_V0] PASS\n');
end
