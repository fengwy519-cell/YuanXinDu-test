function test_summary_json(test_output_dir_base)
% test_summary_json  Task 1 commit C: summary.json 序列化
%
% 测试:
%   单元 (用合成 res, 不跑仿真):
%     T1  simulation mode per-pattern JSON 含 mode/has_truth/algorithm_qc/truth/fit/error
%     T2  measurement mode per-pattern JSON 不含 truth/error
%     T3  NaN 字段在 JSON 中序列化为 null (不是 "NaN")
%     T4  legacy_or_measurement_verdict.value 与 res.verdict_str 一致
%     T5  legacy_or_measurement_verdict.note 在两种模式下不同
%     T6  run-root cell array 输入 → 含 per_pattern 子 dict
%     T7  非法 payload 类型 → error
%     T8  qc_fail 的 res → has_truth=false, theta_*=null
%   集成:
%     T9  run_pattern_telecentricity with viz_dir → per_pattern summary.json 自动写出, 可解析

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    out_dir = ensure_output_dir(test_output_dir_base, 'summary_json');

    cfg = cfg_default();

    %% ====== T1: simulation per_pattern ======
    res = make_synth_res_passing();
    path1 = fullfile(out_dir, 't1_simulation.json');
    s1 = write_summary_json(res, path1, cfg);
    assert(exist(path1, 'file') == 2, 'T1: file not created');
    j1 = parse_json_file(path1);
    assert(strcmp(j1.mode, 'simulation'), sprintf('T1: mode=%s', j1.mode));
    assert(strcmp(j1.pattern_name, 'A2'), 'T1: pattern_name');
    assert(j1.has_truth == true, 'T1: has_truth');
    assert(isfield(j1, 'algorithm_qc'), 'T1: missing algorithm_qc');
    assert(isfield(j1, 'truth') && isfield(j1, 'fit') && isfield(j1, 'error'), ...
        'T1: simulation mode should have truth/fit/error');
    assert(isfield(j1, 'uncertainty'), 'T1: missing uncertainty');
    assert(isfield(j1.algorithm_qc, 'algorithm_qc_stage'), 'T1: missing stage');
    assert(strcmp(j1.algorithm_qc.algorithm_qc_stage, 'legacy_alias'), 'T1: stage tag');
    assert(abs(j1.truth.theta_x_mrad - 0.10) < 1e-12, 'T1: truth.theta_x');
    assert(abs(j1.fit.theta_x_mrad   - 0.0995) < 1e-12, 'T1: fit.theta_x');
    assert(abs(j1.error.theta_x_mrad - (0.0995 - 0.10)) < 1e-12, 'T1: error.theta_x');

    % 同时验证 s1 (写入文件前的 struct) 与 j1 (从 JSON 解析回来的) 在关键字段上一致
    assert(strcmp(s1.mode, j1.mode), 'T1: s1 vs j1 mode');
    assert(s1.has_truth == j1.has_truth, 'T1: s1 vs j1 has_truth');

    %% ====== T2: measurement per_pattern ======
    cfg_meas = cfg; cfg_meas.report_mode = 'measurement';
    cfg_meas = validate_pipeline_config(cfg_meas);
    path2 = fullfile(out_dir, 't2_measurement.json');
    write_summary_json(res, path2, cfg_meas);
    j2 = parse_json_file(path2);
    assert(strcmp(j2.mode, 'measurement'), sprintf('T2: mode=%s', j2.mode));
    assert(~isfield(j2, 'truth'), 'T2: measurement mode should NOT have truth');
    assert(~isfield(j2, 'error'), 'T2: measurement mode should NOT have error');
    assert(isfield(j2, 'fit'), 'T2: should still have fit');
    assert(isfield(j2.legacy_or_measurement_verdict, 'note'), 'T2: missing note');

    %% ====== T3: NaN → null ======
    % uncertainty.U_theta_x_total_k2_mrad 在 Task 1 始终是 NaN
    j3_raw = fileread(path1);
    assert(contains(j3_raw, 'null'), ...
        'T3: JSON should contain "null" tokens for NaN fields');
    assert(~contains(j3_raw, 'NaN'), ...
        'T3: JSON should NOT contain literal "NaN" (use null instead)');

    %% ====== T4: verdict.value 与 res.verdict_str 一致 ======
    assert(strcmp(j1.legacy_or_measurement_verdict.value, res.verdict_str), ...
        sprintf('T4: verdict mismatch: json=%s, res=%s', ...
                j1.legacy_or_measurement_verdict.value, res.verdict_str));

    %% ====== T5: note 两种模式不同 ======
    note_sim = j1.legacy_or_measurement_verdict.note;
    note_meas = j2.legacy_or_measurement_verdict.note;
    assert(~strcmp(note_sim, note_meas), 'T5: notes should differ between modes');
    assert(contains(lower(note_sim), 'simulation'), 'T5: sim note should mention simulation');
    assert(contains(lower(note_meas), 'measurement') || contains(lower(note_meas), 'spec'), ...
        'T5: measurement note should mention measurement/spec');

    %% ====== T6: run-root cell input ======
    res2 = make_synth_res_passing();
    res2.pattern_name = 'B3';
    path6 = fullfile(out_dir, 't6_run_root.json');
    write_summary_json({res, res2}, path6, cfg);
    j6 = parse_json_file(path6);
    assert(strcmp(j6.mode, 'simulation'), 'T6: mode');
    assert(j6.n_patterns == 2, 'T6: n_patterns');
    assert(isfield(j6, 'per_pattern'), 'T6: missing per_pattern dict');
    assert(isfield(j6.per_pattern, 'A2'), 'T6: per_pattern.A2 missing');
    assert(isfield(j6.per_pattern, 'B3'), 'T6: per_pattern.B3 missing');
    assert(isfield(j6, 'truth'), 'T6: run-root truth');
    assert(abs(j6.truth.theta_x_obj_truth_mrad - 0.10) < 1e-12, 'T6: top-level truth');

    %% ====== T7: 非法 payload ======
    threw = false;
    try
        write_summary_json(42, fullfile(out_dir, 't7.json'), cfg);
    catch ME
        threw = strcmp(ME.identifier, 'write_summary_json:invalid');
    end
    assert(threw, 'T7: should error on non-struct/non-cell payload');

    %% ====== T8: qc_fail res → has_truth=false ======
    res_fail = make_synth_res_failing();
    path8 = fullfile(out_dir, 't8_qc_fail.json');
    write_summary_json(res_fail, path8, cfg);
    j8 = parse_json_file(path8);
    assert(j8.has_truth == false, 'T8: qc_fail has_truth should be false');
    % truth.theta_x_mrad should be null (NaN serialization)
    assert(isempty(j8.truth.theta_x_mrad) || ...
           (isnumeric(j8.truth.theta_x_mrad) && isnan(j8.truth.theta_x_mrad)), ...
        'T8: truth.theta_x should be null/NaN for qc_fail');

    fprintf('  T1-T8 (unit): PASSED\n');

    %% ====== T9: 集成 — run_pattern_telecentricity 自动写 summary.json ======
    truth = struct( ...
        'theta_x_obj_truth_mrad', 0.10, ...
        'theta_y_obj_truth_mrad', 0.00, ...
        'stage_apparent_x_mrad',  0.00, ...
        'stage_apparent_y_mrad',  0.00, ...
        'test_mode_str',          'object');
    fuv = struct( ...
        'u_sensor_pix', cfg.sensor_center_u_pix, ...
        'v_sensor_pix', cfg.sensor_center_v_pix, ...
        'field_id', 2);
    sub_dir = ensure_output_dir(out_dir, 't9_integration_viz');
    short_opts = struct( ...
        'N_frame',       3, ...
        'N_round',       1, ...
        'N_z',           5, ...
        'full_pipeline', false, ...
        'viz_level',     'low', ...        % 避免存仿真图加速
        'viz_dir',       sub_dir, ...
        'verbose',       false);
    run_pattern_telecentricity('A2', fuv, truth, cfg, short_opts);
    json_path = fullfile(sub_dir, 'summary.json');
    assert(exist(json_path, 'file') == 2, ...
        sprintf('T9: per-pattern summary.json missing at %s', json_path));
    j9 = parse_json_file(json_path);
    assert(strcmp(j9.mode, 'simulation'), 'T9: integration mode');
    assert(strcmp(j9.pattern_name, 'A2'), 'T9: integration pattern_name');

    fprintf('  T9 (integration): PASSED\n');
    fprintf('test_summary_json: PASSED (9 sub-tests)\n');

end


% ==========================================================
function res = make_synth_res_passing()
% 合成一个 qc_pass 的 res, 模拟仿真 A2 反算 θ=0.10 mrad (拟合 ≈ 0.0995)
res = struct();
res.pattern_name = 'A2';
res.verdict_str  = 'PASS';
res.truth = struct( ...
    'theta_x_obj_truth_mrad', 0.10, ...
    'theta_y_obj_truth_mrad', 0.00, ...
    'stage_apparent_x_mrad',  0.00, ...
    'stage_apparent_y_mrad',  0.00);

% 模拟 per_feature_round 输出的 fres
f1 = struct();
f1.qc_pass                  = true;
f1.qc_reason                = 'ok';
f1.has_truth                = true;
f1.algorithm_qc_pass        = true;
f1.algorithm_qc_reason      = 'ok';
f1.algorithm_qc_stage       = 'legacy_alias';
f1.theta_x_raw_mrad         = 0.0995;
f1.theta_y_raw_mrad         = 0.0005;
f1.theta_raw_mrad           = hypot(0.0995, 0.0005);
f1.theta_x_fit_mrad         = 0.0995;
f1.theta_y_fit_mrad         = 0.0005;
f1.theta_fit_mrad           = hypot(0.0995, 0.0005);
f1.theta_x_truth_mrad       = 0.10;
f1.theta_y_truth_mrad       = 0.00;
f1.theta_truth_mrad         = 0.10;
f1.theta_truth_source       = 'zpoint_truth_wls';
f1.err_theta_x_mrad         = 0.0995 - 0.10;
f1.err_theta_y_mrad         = 0.0005 - 0.00;
f1.err_theta_mrad           = f1.theta_fit_mrad - f1.theta_truth_mrad;
f1.U_theta_x_centroid_mrad  = 0.001;
f1.U_theta_y_centroid_mrad  = 0.001;
f1.U_theta_x_model_mrad     = NaN;
f1.U_theta_y_model_mrad     = NaN;
f1.U_theta_x_wls_mrad       = 0.001;
f1.U_theta_y_wls_mrad       = 0.001;
f1.U_theta_x_total_k2_mrad  = NaN;
f1.U_theta_y_total_k2_mrad  = NaN;
res.all_fres = f1;
end


function res = make_synth_res_failing()
% qc_fail 的 res
res = make_synth_res_passing();
res.verdict_str = '';
res.all_fres(1).qc_pass = false;
res.all_fres(1).has_truth = false;
res.all_fres(1).theta_x_raw_mrad = NaN;
res.all_fres(1).theta_y_raw_mrad = NaN;
res.all_fres(1).theta_raw_mrad = NaN;
res.all_fres(1).theta_x_fit_mrad = NaN;
res.all_fres(1).theta_y_fit_mrad = NaN;
res.all_fres(1).theta_fit_mrad = NaN;
res.all_fres(1).theta_x_truth_mrad = NaN;
res.all_fres(1).theta_y_truth_mrad = NaN;
res.all_fres(1).theta_truth_mrad = NaN;
res.all_fres(1).err_theta_x_mrad = NaN;
res.all_fres(1).err_theta_y_mrad = NaN;
res.all_fres(1).err_theta_mrad = NaN;
res.all_fres(1).algorithm_qc_pass = false;
res.all_fres(1).algorithm_qc_reason = 'mock_fail';
end


function j = parse_json_file(path)
% 读 JSON 并返回 struct (MATLAB jsondecode)
txt = fileread(path);
j = jsondecode(txt);
end
