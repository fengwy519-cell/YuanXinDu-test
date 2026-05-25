function test_chinese_report(test_output_dir_base)
% test_chinese_report  Task 1D: 中文 summary_ch.json + report_ch.md
%
% 测试:
%   T1  per-pattern 模式: summary_ch.json + report_ch.md 同时生成
%   T2  summary_ch.json 与 summary.json 结构字段一致, 但含 description_ch 字段
%   T3  report_ch.md 含中文标题 "远心度仿真算法报告"
%   T4  report_ch.md 含真值/反算/误差/不确定度 4 个数值表/段
%   T5  measurement 模式: report_ch.md 文案切换 (无真值段)
%   T6  run-root cell 输入: report_ch.md 含"多 Pattern"
%   T7  qc_fail 的 res: 不崩溃, 报告显示 FAIL
%   T8  集成: run_pattern_telecentricity with viz_dir → 文件自动生成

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
    out_dir = ensure_output_dir(test_output_dir_base, 'chinese_report');

    cfg = cfg_default();

    %% T1: per-pattern 文件生成
    res = make_synth_res_passing();
    d1 = ensure_output_dir(out_dir, 't1_per_pattern');
    [s1, md1] = write_chinese_report(res, d1, cfg);
    assert(exist(fullfile(d1, 'summary_ch.json'), 'file') == 2, ...
        'T1: summary_ch.json missing');
    assert(exist(fullfile(d1, 'report_ch.md'), 'file') == 2, ...
        'T1: report_ch.md missing');
    assert(isstruct(s1) && isfield(s1, 'mode'), 'T1: returned struct bad');
    assert(ischar(md1) && ~isempty(md1), 'T1: returned md empty');

    %% T2: summary_ch.json 字段结构
    j2 = jsondecode(fileread(fullfile(d1, 'summary_ch.json')));
    assert(strcmp(j2.mode, 'simulation'), 'T2: mode');
    assert(isfield(j2, 'description_ch'), 'T2: missing top description_ch');
    assert(isfield(j2.algorithm_qc, 'description_ch'), 'T2: missing algo_qc description');
    assert(isfield(j2.truth, 'description_ch'), 'T2: missing truth description');
    assert(isfield(j2.uncertainty, 'description_ch'), 'T2: missing uncertainty description');
    assert(contains(j2.legacy_or_measurement_verdict.note, '仿真'), ...
        'T2: note should be in Chinese');

    %% T3: report_ch.md 包含中文标题
    assert(contains(md1, '远心度仿真算法报告'), 'T3: missing main title');
    assert(contains(md1, 'Pattern A2'), 'T3: missing pattern name');

    %% T4: report_ch.md 含 4 个关键数据段
    assert(contains(md1, '## 1. 概述'), 'T4: missing 概述 section');
    assert(contains(md1, '## 2. 注入真值'), 'T4: missing 真值 section');
    assert(contains(md1, '## 3. 算法反算'), 'T4: missing 反算 section');
    assert(contains(md1, '## 4. 反算误差'), 'T4: missing 误差 section');
    assert(contains(md1, '## 5. 不确定度预算'), 'T4: missing 不确定度 section');
    assert(contains(md1, '## 6. 解读'), 'T4: missing 解读 section');
    % 数值检查: θ_x_fit = 0.0995 应出现
    assert(contains(md1, '0.0995'), 'T4: theta_x_fit value missing');

    %% T5: measurement 模式
    cfg_meas = cfg; cfg_meas.report_mode = 'measurement';
    cfg_meas = validate_pipeline_config(cfg_meas);
    d5 = ensure_output_dir(out_dir, 't5_measurement');
    [~, md5] = write_chinese_report(res, d5, cfg_meas);
    assert(contains(md5, '实测模式'), 'T5: should mention 实测模式');
    assert(~contains(md5, '## 2. 注入真值'), 'T5: measurement should NOT have 注入真值 section');
    assert(~contains(md5, '## 4. 反算误差'), 'T5: measurement should NOT have 反算误差 section');

    %% T6: run-root
    res2 = make_synth_res_passing(); res2.pattern_name = 'B3';
    d6 = ensure_output_dir(out_dir, 't6_run_root');
    [~, md6] = write_chinese_report({res, res2}, d6, cfg);
    assert(contains(md6, '多 Pattern') || contains(md6, '多 pattern'), ...
        'T6: should mention multi-pattern');
    assert(contains(md6, '| A2 |'), 'T6: A2 row missing');
    assert(contains(md6, '| B3 |'), 'T6: B3 row missing');
    j6 = jsondecode(fileread(fullfile(d6, 'summary_ch.json')));
    assert(isfield(j6.per_pattern, 'A2') && isfield(j6.per_pattern, 'B3'), ...
        'T6: per_pattern missing');

    %% T7: qc_fail
    res_fail = make_synth_res_failing();
    d7 = ensure_output_dir(out_dir, 't7_qc_fail');
    [~, md7] = write_chinese_report(res_fail, d7, cfg);
    assert(contains(md7, 'FAIL'), 'T7: qc_fail should show FAIL');

    %% T8: 集成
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
    d8 = ensure_output_dir(out_dir, 't8_integration');
    short_opts = struct( ...
        'N_frame',       3, ...
        'N_round',       1, ...
        'N_z',           5, ...
        'full_pipeline', false, ...
        'viz_level',     'low', ...
        'viz_dir',       d8, ...
        'verbose',       false);
    run_pattern_telecentricity('A2', fuv, truth, cfg, short_opts);
    assert(exist(fullfile(d8, 'summary_ch.json'), 'file') == 2, ...
        'T8: integration summary_ch.json missing');
    assert(exist(fullfile(d8, 'report_ch.md'), 'file') == 2, ...
        'T8: integration report_ch.md missing');

    fprintf('test_chinese_report: PASSED (8 sub-tests)\n');

end


function res = make_synth_res_passing()
res = struct();
res.pattern_name = 'A2';
res.verdict_str  = 'PASS';
res.truth = struct( ...
    'theta_x_obj_truth_mrad', 0.10, ...
    'theta_y_obj_truth_mrad', 0.00, ...
    'stage_apparent_x_mrad',  0.00, ...
    'stage_apparent_y_mrad',  0.00);
f1 = struct();
f1.qc_pass = true;
f1.qc_reason = 'ok';
f1.has_truth = true;
f1.algorithm_qc_pass = true;
f1.algorithm_qc_reason = 'ok';
f1.algorithm_qc_stage = 'legacy_alias';
f1.theta_x_raw_mrad = 0.0995;
f1.theta_y_raw_mrad = 0.0005;
f1.theta_raw_mrad   = hypot(0.0995, 0.0005);
f1.theta_x_fit_mrad = 0.0995;
f1.theta_y_fit_mrad = 0.0005;
f1.theta_fit_mrad   = hypot(0.0995, 0.0005);
f1.theta_x_truth_mrad = 0.10;
f1.theta_y_truth_mrad = 0.00;
f1.theta_truth_mrad   = 0.10;
f1.theta_truth_source = 'zpoint_truth_wls';
f1.err_theta_x_mrad = 0.0995 - 0.10;
f1.err_theta_y_mrad = 0.0005;
f1.err_theta_mrad   = f1.theta_fit_mrad - 0.10;
f1.U_theta_x_centroid_mrad = 0.013;
f1.U_theta_y_centroid_mrad = 0.012;
f1.U_theta_x_model_mrad = NaN;
f1.U_theta_y_model_mrad = NaN;
f1.U_theta_x_wls_mrad = 0.013;
f1.U_theta_y_wls_mrad = 0.012;
f1.U_theta_x_total_k2_mrad = NaN;
f1.U_theta_y_total_k2_mrad = NaN;
res.all_fres = f1;
end


function res = make_synth_res_failing()
res = make_synth_res_passing();
res.verdict_str = '';
f1 = res.all_fres(1);
f1.qc_pass = false;
f1.qc_reason = 'mock_fail';
f1.has_truth = false;
f1.algorithm_qc_pass = false;
f1.algorithm_qc_reason = 'mock_fail';
f1.theta_x_raw_mrad = NaN; f1.theta_y_raw_mrad = NaN; f1.theta_raw_mrad = NaN;
f1.theta_x_fit_mrad = NaN; f1.theta_y_fit_mrad = NaN; f1.theta_fit_mrad = NaN;
f1.theta_x_truth_mrad = NaN; f1.theta_y_truth_mrad = NaN; f1.theta_truth_mrad = NaN;
f1.err_theta_x_mrad = NaN; f1.err_theta_y_mrad = NaN; f1.err_theta_mrad = NaN;
res.all_fres = f1;
end
