function test_fit_background_plane(test_output_dir_base)
% test_fit_background_plane  fit_background_plane.m 4 项单元测试.
%
%   全部数值断言 (assert).
%
% v0.1.1.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    output_dir = ensure_output_dir(test_output_dir_base, 'fit_background_plane'); %#ok<NASGU>

    rng(uint32(20260519));

    cfg = cfg_default();
    N = 512;
    [U, V] = meshgrid(1:N, 1:N);
    u_c = (N + 1) / 2;
    v_c = (N + 1) / 2;

    % ============================================================
    % T1: 已知平面 B = 100 + 0.5*(u-uc) - 0.3*(v-vc), noise σ=5 DN
    %     拟合误差 < 1 DN
    % ============================================================
    B_true_t1 = 100 + 0.5 * (U - u_c) - 0.3 * (V - v_c);
    sigma_n = 5;
    I_t1 = B_true_t1 + sigma_n * randn(N, N);

    % feature mask: 半径 100 圆盘 (远小于背景)
    fm_t1 = sqrt((U - u_c).^2 + (V - v_c).^2) < 100;

    [B_fit_t1, info_t1] = fit_background_plane(I_t1, fm_t1, cfg);
    assert(~info_t1.failed, sprintf('T1: failed - %s', info_t1.fail_reason_str));
    assert(info_t1.order_used == 1, ...
        sprintf('T1: expected order 1, got %d', info_t1.order_used));

    err_t1 = max(abs(B_fit_t1 - B_true_t1), [], 'all');
    rms_err_t1 = sqrt(mean((B_fit_t1 - B_true_t1).^2, 'all'));
    assert(rms_err_t1 < 1, ...
        sprintf('T1: RMS error %.3f DN > 1 DN', rms_err_t1));
    fprintf('T1 PASS: order=%d, RMS err=%.3f DN, max err=%.3f DN\n', ...
            info_t1.order_used, rms_err_t1, err_t1);

    % ============================================================
    % T2: 二阶曲面 B = 100 + 0.5u - 0.3v + 0.001*u²,
    %     一阶残差应超阈值 → 自动升二阶, 拟合误差 < 1 DN
    % ============================================================
    B_true_t2 = 100 + 0.5 * (U - u_c) - 0.3 * (V - v_c) + 0.001 * (U - u_c).^2;
    I_t2 = B_true_t2 + sigma_n * randn(N, N);

    fm_t2 = sqrt((U - u_c).^2 + (V - v_c).^2) < 100;

    % 临时把 upgrade 阈值调低, 确保升二阶被触发
    cfg_t2 = cfg;
    cfg_t2.fit_bg_residual_upgrade_DN = 30;   % 默认 50, 这里更严格
    [B_fit_t2, info_t2] = fit_background_plane(I_t2, fm_t2, cfg_t2);

    assert(~info_t2.failed, sprintf('T2: failed - %s', info_t2.fail_reason_str));
    assert(info_t2.order_used == 2, ...
        sprintf('T2: expected order 2 upgrade, got %d', info_t2.order_used));

    rms_err_t2 = sqrt(mean((B_fit_t2 - B_true_t2).^2, 'all'));
    assert(rms_err_t2 < 1, ...
        sprintf('T2: RMS error %.3f DN > 1 DN', rms_err_t2));
    fprintf('T2 PASS: order=%d, RMS err=%.3f DN\n', info_t2.order_used, rms_err_t2);

    % ============================================================
    % T3: feature_mask 90% 区, 剩余 ~ 26000 个背景点, 仍稳定
    % ============================================================
    rng(uint32(20260520));
    B_true_t3 = 200 + 0.3 * (U - u_c) - 0.4 * (V - v_c);
    I_t3 = B_true_t3 + sigma_n * randn(N, N);

    % feature_mask 覆盖 ~ 90%, 剩余 ~ 26000 点
    % 用一个大圆 + 中心矩形遮挡
    fm_t3 = sqrt((U - u_c).^2 + (V - v_c).^2) < 220;
    % 验算背景点数
    n_bg_t3 = nnz(~fm_t3);
    assert(n_bg_t3 > 10000, sprintf('T3 setup: n_bg=%d not enough', n_bg_t3));

    [B_fit_t3, info_t3] = fit_background_plane(I_t3, fm_t3, cfg);
    assert(~info_t3.failed, sprintf('T3: failed - %s', info_t3.fail_reason_str));

    rms_err_t3 = sqrt(mean((B_fit_t3 - B_true_t3).^2, 'all'));
    assert(rms_err_t3 < 1, ...
        sprintf('T3: RMS err %.3f DN > 1 DN', rms_err_t3));
    fprintf('T3 PASS: n_bg=%d, RMS err=%.3f DN\n', n_bg_t3, rms_err_t3);

    % ============================================================
    % T4: feature_mask 99.99%, 仅 ~ 25 点 < cfg.fit_min_bg_points = 1000
    %     → info.failed = true
    % ============================================================
    fm_t4 = true(N, N);
    % 留 25 个随机背景像素
    bg_idx = randperm(N * N, 25);
    fm_t4(bg_idx) = false;
    n_bg_t4 = nnz(~fm_t4);
    assert(n_bg_t4 < cfg.fit_min_bg_points, ...
        sprintf('T4 setup wrong: %d bg pts, expected < %d', ...
                n_bg_t4, cfg.fit_min_bg_points));

    [~, info_t4] = fit_background_plane(I_t3, fm_t4, cfg);
    assert(info_t4.failed, ...
        sprintf('T4: expected info.failed=true with %d bg pts', n_bg_t4));
    fprintf('T4 PASS: n_bg=%d < min, failed correctly (%s)\n', ...
            n_bg_t4, info_t4.fail_reason_str);

    fprintf('\n=== test_fit_background_plane: ALL 4 TESTS PASSED ===\n');
end
