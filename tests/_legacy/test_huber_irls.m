function test_huber_irls(test_output_dir_base)
% test_huber_irls  huber_irls.m 5 项单元测试.
%
%   test_huber_irls()
%   test_huber_irls(test_output_dir_base)
%
% 全部数值断言 (assert), 不依赖目视检查.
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
    output_dir = ensure_output_dir(test_output_dir_base, 'huber_irls'); %#ok<NASGU>

    rng(uint32(20260519));

    % ============================================================
    % T1: 无 outlier, n=100, 与 OLS 一致 (差 < 1e-10)
    % ============================================================
    n = 100;
    X = [randn(n, 1), randn(n, 1)];
    beta_true = [2.0; -1.5];
    y = X * beta_true + 0.1 * randn(n, 1);

    [beta_ols, ~] = huber_irls(X, y, 1.345, 200, 1e-14, true);

    % 直接 OLS (含截距)
    X_design = [ones(n, 1), X];
    beta_ref = X_design \ y;

    err_t1 = max(abs(beta_ols - beta_ref));
    assert(err_t1 < 1e-10, ...
        sprintf('T1: max diff Huber vs OLS = %.3e > 1e-10', err_t1));
    fprintf('T1 PASS: no outlier, diff to OLS = %.3e\n', err_t1);

    % ============================================================
    % T2: 10% outlier (5σ 外), Huber 接近真值, |β - β_true| < 0.01
    % ============================================================
    n = 500;
    X = randn(n, 1);
    beta_true_intercept = 1.0;
    beta_true_slope     = 2.0;
    sigma_n = 0.1;
    y = beta_true_intercept + beta_true_slope * X + sigma_n * randn(n, 1);

    % 随机 10% 加 5σ outlier
    n_out = round(0.1 * n);
    idx_out = randperm(n, n_out);
    sign_out = sign(randn(n_out, 1));
    sign_out(sign_out == 0) = 1;
    y(idx_out) = y(idx_out) + sign_out * 5 * sigma_n * 50;

    [beta_huber, info_t2] = huber_irls(X, y, 1.345, 200, 1e-10, true);

    err_intercept = abs(beta_huber(1) - beta_true_intercept);
    err_slope     = abs(beta_huber(2) - beta_true_slope);
    assert(err_intercept < 0.01 && err_slope < 0.01, ...
        sprintf('T2: |Δintercept|=%.4f, |Δslope|=%.4f, expected < 0.01', ...
                err_intercept, err_slope));
    assert(info_t2.converged, 'T2: huber did not converge');
    fprintf('T2 PASS: 10%% outlier, |Δintercept|=%.4f, |Δslope|=%.4f\n', ...
            err_intercept, err_slope);

    % ============================================================
    % T3: 50% outlier, Huber 稳定 (不发散)
    % ============================================================
    n = 500;
    X = randn(n, 1);
    sigma_n = 0.1;
    y = beta_true_intercept + beta_true_slope * X + sigma_n * randn(n, 1);

    n_out = round(0.5 * n);
    idx_out = randperm(n, n_out);
    y(idx_out) = y(idx_out) + 10 * sigma_n * randn(n_out, 1) * 10;

    [beta_huber3, info_t3] = huber_irls(X, y, 1.345, 200, 1e-8, true);

    assert(all(isfinite(beta_huber3)), 'T3: huber produced non-finite output');
    assert(abs(beta_huber3(2)) < 10, ...
        sprintf('T3: slope %.3f explodes', beta_huber3(2)));
    assert(~info_t3.failed, 'T3: info.failed should be false');
    fprintf('T3 PASS: 50%% outlier, slope=%.3f (stable)\n', beta_huber3(2));

    % ============================================================
    % T4: 奇异矩阵 X = [1 1; 1 1], info.failed = true
    % ============================================================
    X_sing = [1, 1; 1, 1];
    y_sing = [1; 2];
    [~, info_t4] = huber_irls(X_sing, y_sing, 1.345, 50, 1e-6, false);
    assert(info_t4.failed, 'T4: expected info.failed = true on singular matrix');
    fprintf('T4 PASS: singular X detected (reason=%s)\n', info_t4.fail_reason_str);

    % ============================================================
    % T5: 单列 X, 退化为标量斜率 (无截距)
    % ============================================================
    n = 200;
    X = (1:n)';
    slope_true = 0.7;
    y = slope_true * X + 0.05 * randn(n, 1);

    [beta_t5, info_t5] = huber_irls(X, y, 1.345, 200, 1e-10, false);

    assert(numel(beta_t5) == 1, ...
        sprintf('T5: expected 1 coefficient, got %d', numel(beta_t5)));
    assert(abs(beta_t5 - slope_true) < 0.01, ...
        sprintf('T5: |slope-true| = %.4f', abs(beta_t5 - slope_true)));
    assert(info_t5.converged, 'T5: did not converge');
    fprintf('T5 PASS: single-column, slope=%.4f (truth=%.4f)\n', beta_t5, slope_true);

    fprintf('\n=== test_huber_irls: ALL 5 TESTS PASSED ===\n');
end
