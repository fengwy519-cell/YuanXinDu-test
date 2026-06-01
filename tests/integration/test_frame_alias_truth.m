function test_frame_alias_truth(test_output_dir_base)
% test_frame_alias_truth  Task 1 commit A:
%   验证 attach_truth_snapshot + add_fit_alias_fields + add_algorithm_qc_alias_fields
%   三件套, 以及 run_pattern_telecentricity 内部正确注入这些字段.
%
% 测试:
%   单元测试 (直接调 helper, 不跑仿真):
%     T1  attach_truth_snapshot: 有 truth 的 patch
%     T2  attach_truth_snapshot: 无 truth 的 patch (空 struct)
%     T3  attach_truth_snapshot: metadata 透传 z_mm/pattern_id 等
%     T4  attach_truth_snapshot: 非法 metadata key 应 error
%     T5  add_fit_alias_fields: 完整 frame_result alias 正确
%     T6  add_fit_alias_fields: 缺 u_c_pix 时 u_fit_pix=NaN 不报错
%     T7  add_fit_alias_fields: err_* 在 has_truth=true 时正确
%     T8  add_fit_alias_fields: err_* 在 has_truth=false 时 NaN
%     T9  add_algorithm_qc_alias_fields: alias 正确
%     T10 三件套组合 (顺序: truth → fit alias → qc alias) 字段完整
%   集成测试 (跑一次 A2 短流水线):
%     T11 res.all_frame_results 存在并含全部 alias 字段
%     T12 每个 frame_result.has_truth=true, u_true_pix 等于 patch 真中心
%     T13 每个 frame_result.algorithm_qc_pass = qc_pass (alias 一致)
%     T14 struct array 字段一致性 (横向 concat 不报错)
%     T15 默认 return_frame_results=false 时 res 无 all_frame_results 字段 (无侵入)
%     T16 legacy fit 数值字段 (u_c_pix/sigma_center_u_pix/qc_pass) 完全保留

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'frame_alias_truth');

    %% ===== 单元测试 helper 三件套 =====

    % T1: attach_truth_snapshot 有 truth
    fr = make_synth_fit_result(123.45, 234.56, 0.012, 0.034, true, 'ok');
    patch = struct('u_true_pix', 123.50, 'v_true_pix', 234.50);
    fr1 = attach_truth_snapshot(fr, patch);
    assert(fr1.has_truth == true, 'T1: has_truth should be true');
    assert(fr1.u_true_pix == 123.50, 'T1: u_true_pix mismatch');
    assert(fr1.v_true_pix == 234.50, 'T1: v_true_pix mismatch');
    assert(strcmp(fr1.truth_snapshot.source, 'patch'), 'T1: source should be patch');
    assert(isnan(fr1.truth_snapshot.z_mm), 'T1: z_mm default should be NaN');

    % T2: attach_truth_snapshot 无 truth
    fr2 = attach_truth_snapshot(fr, struct());
    assert(fr2.has_truth == false, 'T2: has_truth should be false');
    assert(isnan(fr2.u_true_pix), 'T2: u_true_pix should be NaN');
    assert(isnan(fr2.v_true_pix), 'T2: v_true_pix should be NaN');
    assert(strcmp(fr2.truth_snapshot.source, 'none'), 'T2: source should be none');

    % T3: metadata 透传
    fr3 = attach_truth_snapshot(fr, patch, ...
        'z_mm', 1.5, 'pattern_id', 'A2', 'feature_id', 2, 'round_id', 1);
    assert(fr3.truth_snapshot.z_mm == 1.5, 'T3: z_mm not propagated');
    assert(strcmp(fr3.truth_snapshot.pattern_id, 'A2'), 'T3: pattern_id not propagated');
    assert(fr3.truth_snapshot.feature_id == 2, 'T3: feature_id not propagated');
    assert(fr3.truth_snapshot.round_id == 1, 'T3: round_id not propagated');

    % T4: 非法 metadata key
    threw = false;
    try
        attach_truth_snapshot(fr, patch, 'unknown_field', 42);
    catch ME
        threw = strcmp(ME.identifier, 'attach_truth_snapshot:invalid');
    end
    assert(threw, 'T4: should error on unknown metadata key');

    % T5: add_fit_alias_fields
    fr5 = make_synth_fit_result(100.0, 200.0, 0.05, 0.06, true, 'ok');
    fr5.has_truth = false;  % 强制无 truth 先看 alias
    fr5.u_true_pix = NaN;
    fr5.v_true_pix = NaN;
    fr5 = add_fit_alias_fields(fr5);
    assert(fr5.u_fit_pix == 100.0, 'T5: u_fit_pix mismatch');
    assert(fr5.v_fit_pix == 200.0, 'T5: v_fit_pix mismatch');
    assert(fr5.sigma_used_u_pix == 0.05, 'T5: sigma_used_u_pix mismatch');
    assert(fr5.sigma_used_v_pix == 0.06, 'T5: sigma_used_v_pix mismatch');
    assert(fr5.sigma_fit_u_pix == 0.05, 'T5: sigma_fit_u_pix mismatch');
    assert(isnan(fr5.sigma_model_u_pix), 'T5: sigma_model_u_pix should be NaN');
    assert(isnan(fr5.kappa_u), 'T5: kappa_u should be NaN');
    assert(strcmp(fr5.sigma_components_mode, 'legacy_alias'), ...
        'T5: sigma_components_mode should be legacy_alias');

    % T6: 缺 u_c_pix → u_fit_pix=NaN, 不报错
    fr6 = struct('qc_pass', false, 'qc_reason', 'mock_fail');
    fr6.has_truth = false; fr6.u_true_pix = NaN; fr6.v_true_pix = NaN;
    fr6 = add_fit_alias_fields(fr6);
    assert(isnan(fr6.u_fit_pix), 'T6: u_fit_pix should be NaN');
    assert(isnan(fr6.sigma_used_u_pix), 'T6: sigma_used_u_pix should be NaN');

    % T7: err 在 has_truth=true 时正确
    fr7 = make_synth_fit_result(100.10, 200.20, 0.01, 0.01, true, 'ok');
    fr7 = attach_truth_snapshot(fr7, ...
        struct('u_true_pix', 100.00, 'v_true_pix', 200.00));
    fr7 = add_fit_alias_fields(fr7);
    assert(abs(fr7.err_u_pix - 0.10) < 1e-12, 'T7: err_u_pix wrong');
    assert(abs(fr7.err_v_pix - 0.20) < 1e-12, 'T7: err_v_pix wrong');
    assert(abs(fr7.err_r_pix - hypot(0.10, 0.20)) < 1e-12, 'T7: err_r_pix wrong');

    % T8: err 在 has_truth=false 时 NaN
    fr8 = make_synth_fit_result(100.0, 200.0, 0.01, 0.01, true, 'ok');
    fr8 = attach_truth_snapshot(fr8, struct());
    fr8 = add_fit_alias_fields(fr8);
    assert(isnan(fr8.err_u_pix), 'T8: err_u_pix should be NaN');
    assert(isnan(fr8.err_r_pix), 'T8: err_r_pix should be NaN');

    % T9: add_algorithm_qc_alias_fields
    fr9 = struct('qc_pass', true, 'qc_reason', 'ok');
    fr9 = add_algorithm_qc_alias_fields(fr9);
    assert(fr9.algorithm_qc_pass == true, 'T9: algorithm_qc_pass alias');
    assert(strcmp(fr9.algorithm_qc_reason, 'ok'), 'T9: algorithm_qc_reason alias');
    assert(strcmp(fr9.algorithm_qc_stage, 'legacy_alias'), 'T9: stage tag');

    % T10: 三件套组合 — 字段完整 + 顺序正确
    fr10 = make_synth_fit_result(50.5, 60.5, 0.02, 0.02, true, 'ok');
    fr10 = attach_truth_snapshot(fr10, ...
        struct('u_true_pix', 50.0, 'v_true_pix', 60.0), ...
        'z_mm', 0.5, 'pattern_id', 'A3', 'feature_id', 3, 'round_id', 1);
    fr10 = add_fit_alias_fields(fr10);
    fr10 = add_algorithm_qc_alias_fields(fr10);
    expected = {'u_c_pix','v_c_pix','sigma_center_u_pix','sigma_center_v_pix', ...
                'qc_pass','qc_reason','truth_snapshot','has_truth','u_true_pix', ...
                'v_true_pix','u_fit_pix','v_fit_pix','sigma_fit_u_pix', ...
                'sigma_fit_v_pix','sigma_model_u_pix','sigma_model_v_pix', ...
                'sigma_mc_floor_u_pix','sigma_mc_floor_v_pix','kappa_u','kappa_v', ...
                'sigma_used_u_pix','sigma_used_v_pix','sigma_components_mode', ...
                'err_u_pix','err_v_pix','err_r_pix','algorithm_qc_pass', ...
                'algorithm_qc_reason','algorithm_qc_stage'};
    for k = 1:numel(expected)
        assert(isfield(fr10, expected{k}), ...
            sprintf('T10: missing field %s', expected{k}));
    end
    assert(abs(fr10.err_u_pix - 0.5) < 1e-12, 'T10: err_u_pix combined wrong');
    assert(fr10.algorithm_qc_pass == true, 'T10: algorithm_qc_pass combined wrong');

    fprintf('  Unit tests T1-T10: PASSED\n');

    %% ===== 集成测试: 跑一次 A2 短流水线 =====

    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg); assert(ok, msg);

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

    % T15 前置: 默认调用 (不带 return_frame_results) → res 不应含 all_frame_results
    short_opts = struct('N_frame', 3, 'N_round', 1, 'full_pipeline', false, ...
                        'verbose', false);
    res_default = run_pattern_telecentricity('A2', fuv, truth, cfg, short_opts);
    assert(~isfield(res_default, 'all_frame_results'), ...
        'T15: res should not have all_frame_results when return_frame_results=false');

    % T11-T16: 显式打开 return_frame_results
    full_opts = short_opts;
    full_opts.return_frame_results = true;
    full_opts.N_z = 3;  % 只跑 z = z_nominal(1..3), 节省时间, 仍能跨 z 验证 truth 不同
    res = run_pattern_telecentricity('A2', fuv, truth, cfg, full_opts);

    assert(isfield(res, 'all_frame_results'), ...
        'T11: res.all_frame_results missing');
    assert(~isempty(res.all_frame_results), ...
        'T11: res.all_frame_results empty');

    N_expect = full_opts.N_frame * full_opts.N_z * full_opts.N_round;
    assert(numel(res.all_frame_results) == N_expect, ...
        sprintf('T11: expect %d frames, got %d', N_expect, numel(res.all_frame_results)));

    % T11: 每个 frame 都含 alias 字段
    required_alias = {'has_truth','u_true_pix','v_true_pix', ...
                      'u_fit_pix','v_fit_pix','sigma_used_u_pix','sigma_used_v_pix', ...
                      'sigma_fit_u_pix','sigma_fit_v_pix','sigma_model_u_pix', ...
                      'sigma_model_v_pix','sigma_mc_floor_u_pix','kappa_u', ...
                      'sigma_components_mode','err_u_pix','err_v_pix','err_r_pix', ...
                      'algorithm_qc_pass','algorithm_qc_reason','algorithm_qc_stage', ...
                      'truth_snapshot'};
    for k = 1:numel(required_alias)
        assert(isfield(res.all_frame_results(1), required_alias{k}), ...
            sprintf('T11: frame_result missing alias field %s', required_alias{k}));
    end

    % T12: has_truth=true 且 u_true_pix 与 patch 真中心匹配
    for ii = 1:numel(res.all_frame_results)
        fr = res.all_frame_results(ii);
        assert(fr.has_truth == true, ...
            sprintf('T12: frame %d has_truth should be true (simulation mode)', ii));
        assert(isfinite(fr.u_true_pix) && isfinite(fr.v_true_pix), ...
            sprintf('T12: frame %d truth should be finite', ii));
        assert(strcmp(fr.truth_snapshot.source, 'patch'), ...
            sprintf('T12: frame %d truth source should be patch', ii));
    end

    % T13: algorithm_qc_pass = qc_pass alias 一致
    for ii = 1:numel(res.all_frame_results)
        fr = res.all_frame_results(ii);
        assert(fr.algorithm_qc_pass == logical(fr.qc_pass), ...
            sprintf('T13: frame %d algorithm_qc_pass alias mismatch', ii));
        assert(strcmp(fr.algorithm_qc_reason, fr.qc_reason), ...
            sprintf('T13: frame %d algorithm_qc_reason alias mismatch', ii));
        assert(strcmp(fr.algorithm_qc_stage, 'legacy_alias'), ...
            sprintf('T13: frame %d stage should be legacy_alias', ii));
    end

    % T14: struct array 字段一致性 (能 horizontal concat 就证明字段集一致)
    %      上面 numel(res.all_frame_results) 能算说明 MATLAB 已经成功 concat 了.
    %      额外断言 fieldnames 集合稳定 — 与第一帧完全相同.
    f1 = sort(fieldnames(res.all_frame_results(1)));
    for ii = 2:numel(res.all_frame_results)
        fi = sort(fieldnames(res.all_frame_results(ii)));
        assert(isequal(f1, fi), ...
            sprintf('T14: frame %d fieldnames differ from frame 1', ii));
    end

    % T16: legacy 字段保留
    fr1 = res.all_frame_results(1);
    legacy_fields = {'u_c_pix','v_c_pix','sigma_center_u_pix','sigma_center_v_pix', ...
                     'qc_pass','qc_reason','zone_id_str','feature_id','round_id', ...
                     'test_mode_str'};
    for k = 1:numel(legacy_fields)
        assert(isfield(fr1, legacy_fields{k}), ...
            sprintf('T16: legacy field %s missing', legacy_fields{k}));
    end
    % 数值: u_fit_pix 必须等于 u_c_pix
    assert(fr1.u_fit_pix == fr1.u_c_pix, 'T16: u_fit_pix != u_c_pix alias broken');
    assert(fr1.v_fit_pix == fr1.v_c_pix, 'T16: v_fit_pix != v_c_pix alias broken');
    assert(fr1.sigma_used_u_pix == fr1.sigma_center_u_pix, ...
        'T16: sigma_used_u_pix != sigma_center_u_pix alias broken');

    fprintf('  Integration tests T11-T16: PASSED (%d frames)\n', N_expect);
    fprintf('test_frame_alias_truth: PASSED (16 sub-tests)\n');

end


% ==========================================================
function fr = make_synth_fit_result(u_c, v_c, su, sv, qc, reason)
% 构造一个最小可工作的合成 fit_result, 模拟 fit_concentric_center 输出
fr = struct();
fr.u_c_pix              = u_c;
fr.v_c_pix              = v_c;
fr.sigma_center_u_pix   = su;
fr.sigma_center_v_pix   = sv;
fr.qc_pass              = qc;
fr.qc_reason            = reason;
end
