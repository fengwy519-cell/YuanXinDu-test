function test_run_pattern_telecentricity(test_output_dir_base)
% test_run_pattern_telecentricity  smoke test: A2 + B3 各跑一次, 验证流水线打通
%
% 为节省时间, 用缩小的 N_frame/N_round 而非 cfg 默认.
% 断言: qc_pass=true, |θ_recovered - θ_truth| 在合理范围.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));
    addpath(fullfile(proj_root, 'viz'));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'run_pattern_telecentricity');

    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg); assert(ok, msg);

    truth = struct( ...
        'theta_x_obj_truth_mrad', 0.10, ...
        'theta_y_obj_truth_mrad', 0.00, ...
        'stage_apparent_x_mrad',  0.00, ...
        'stage_apparent_y_mrad',  0.00, ...
        'test_mode_str',          'object');

    fast_opts = struct( ...
        'N_frame',       5, ...      % v0.1.1 默认 30 → 5 加速
        'N_round',       1, ...
        'full_pipeline', true, ...
        'verbose',       false);

    % T1: A2 — 反算误差应 < 0.05 mrad (留宽容度, N_frame=5 噪声放大)
    fuv_A2 = struct('u_sensor_pix', 2048, 'v_sensor_pix', 2048, 'field_id', 2);
    t0 = tic;
    res_A2 = run_pattern_telecentricity('A2', fuv_A2, truth, cfg, fast_opts);
    fprintf('  A2: θ_x=%.4f (truth 0.10), qc=%s, %.1fs\n', ...
        res_A2.theta_x_recovered_mrad, ...
        ternary(res_A2.qc_pass, 'PASS', 'FAIL'), toc(t0));

    assert(res_A2.qc_pass, sprintf('A2 qc fail: %s', res_A2.qc_reason));
    err_A2 = abs(res_A2.theta_x_recovered_mrad - truth.theta_x_obj_truth_mrad);
    assert(err_A2 < 0.05, sprintf('A2 θ_x recovery error %.4f > 0.05 mrad', err_A2));
    assert(strcmp(res_A2.zone_id_str, 'F02_A2'), ...
        sprintf('zone_id_str=%s, expected F02_A2', res_A2.zone_id_str));

    % T2: B3 (单线十字) — 反算误差应 < 0.1 mrad
    fuv_B3 = struct('u_sensor_pix', 2048, 'v_sensor_pix', 2048, 'field_id', 7);
    t0 = tic;
    res_B3 = run_pattern_telecentricity('B3', fuv_B3, truth, cfg, fast_opts);
    fprintf('  B3: θ_x=%.4f (truth 0.10), qc=%s, %.1fs\n', ...
        res_B3.theta_x_recovered_mrad, ...
        ternary(res_B3.qc_pass, 'PASS', 'FAIL'), toc(t0));

    assert(res_B3.qc_pass, sprintf('B3 qc fail: %s', res_B3.qc_reason));
    err_B3 = abs(res_B3.theta_x_recovered_mrad - truth.theta_x_obj_truth_mrad);
    assert(err_B3 < 0.1, sprintf('B3 θ_x recovery error %.4f > 0.10 mrad', err_B3));

    % T3: full_pipeline=true → summary 应非空
    assert(~isempty(res_A2.summary), 'A2 summary should not be empty');
    assert(isfield(res_A2.summary, 'verdict_mode_str'), ...
        'summary missing verdict_mode_str');

    % T4: full_pipeline=false → summary 应为 []
    fast_opts_no_full = fast_opts;
    fast_opts_no_full.full_pipeline = false;
    res_short = run_pattern_telecentricity('A2', fuv_A2, truth, cfg, fast_opts_no_full);
    assert(isempty(res_short.summary), ...
        'full_pipeline=false should give empty summary');
    assert(res_short.qc_pass, 'A2 short pipeline qc fail');

    fprintf('test_run_pattern_telecentricity: PASSED (A2 err=%.4f, B3 err=%.4f mrad)\n', ...
        err_A2, err_B3);
end


function s = ternary(cond, a, b)
    if cond, s = a; else, s = b; end
end
