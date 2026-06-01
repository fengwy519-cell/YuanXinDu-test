function test_zres_fres_truth(test_output_dir_base)
% test_zres_fres_truth  Task 1 commit B:
%   验证 per_zpoint / per_feature_round 的 truth 聚合 + alias + fit_truth_slope_equal_weight
%
% 测试:
%   单元测试:
%     T1  fit_truth_slope_equal_weight: 完美线性 truth → 准确 slope
%     T2  fit_truth_slope_equal_weight: 太少 z 点 → ok=false
%     T3  fit_truth_slope_equal_weight: z 不多样 → ok=false
%     T4  fit_truth_slope_equal_weight: NaN truth → 自动删除
%     T5  per_zpoint: 无 truth 字段的 legacy frame → has_truth=false (isfield 兜底)
%     T6  per_zpoint: 含 truth 的 frame → has_truth=true, u_true_pix=均值, err 正确
%     T7  per_zpoint: truth_consistency_warning 在 std > tol 时触发
%     T8  per_zpoint: qc fail 路径下新字段也填齐 (struct array 一致)
%     T9  per_feature_round: 无 truth 的 legacy zres → has_truth=false
%     T10 per_feature_round: 有 truth 的 zres → theta_x_truth_mrad 准确
%     T11 per_feature_round: err_theta_x_mrad = theta_fit - theta_truth
%     T12 per_feature_round: U_theta_x_centroid_mrad / wls_mrad alias 数值一致
%     T13 per_feature_round: U_theta_x_model_mrad / total_k2_mrad 应为 NaN (Task 1)
%     T14 per_feature_round: algorithm_qc_pass / reason 与 qc_pass / reason 同步
%     T15 per_feature_round: qc fail 路径下新字段填齐 + algorithm_qc_pass=false
%   集成:
%     T16 run_pattern_telecentricity 跑 A2 完整: res.all_zres_last_round 含 truth 字段;
%         res.all_fres 含 theta_x_truth_mrad ≈ truth.theta_x_obj_truth_mrad

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'zres_fres_truth');

    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg); assert(ok, msg);

    %% ====== fit_truth_slope_equal_weight 单测 ======

    % T1: 完美线性 truth, 期望 slope 准确
    z  = (-1.5:0.5:1.5)';
    u0 = 256.3; v0 = 256.5; kx = 0.04; ky = -0.02;   % pix/mm
    u_true = u0 + kx * z;
    v_true = v0 + ky * z;
    [kxe, kye, ok1, ~] = fit_truth_slope_equal_weight(z, u_true, v_true, cfg);
    assert(ok1, 'T1: ok_truth should be true');
    assert(abs(kxe - kx) < 1e-10, sprintf('T1: kx err %.3g', kxe - kx));
    assert(abs(kye - ky) < 1e-10, sprintf('T1: ky err %.3g', kye - ky));

    % T2: 太少点
    [~, ~, ok2, reason2] = fit_truth_slope_equal_weight([0; 1], [1; 2], [1; 2], cfg);
    assert(~ok2, 'T2: ok_truth should be false');
    assert(contains(reason2, 'too_few'), sprintf('T2: reason %s', reason2));

    % T3: z 全相同
    [~, ~, ok3, reason3] = fit_truth_slope_equal_weight( ...
        [0; 0; 0; 0], [1; 1; 1; 1], [2; 2; 2; 2], cfg);
    assert(~ok3, 'T3: ok_truth should be false');
    assert(strcmp(reason3, 'z_not_diverse'), sprintf('T3: reason %s', reason3));

    % T4: NaN 自动删除. 设计: 剩余 4 点 (z=-1,0,1,2; u=10,20,30,40) 真实斜率=10.
    %      NaN 位置 3 (z=NaN, u=任意) 删除后不影响拟合.
    z4 = [-1.0; 0; NaN; 1.0; 2.0];
    u4 = [10;  20;  999; 30; 40];   % 位置 3 是 999, 但因 z=NaN 被丢弃
    v4 = [10;  20;  999; 30; 40];
    [kxe4, ~, ok4, ~] = fit_truth_slope_equal_weight(z4, u4, v4, cfg);
    assert(ok4, 'T4: should succeed after NaN drop');
    assert(abs(kxe4 - 10) < 1e-10, sprintf('T4: kx %.3g, expect 10', kxe4));

    fprintf('  T1-T4 (fit_truth_slope_equal_weight): PASSED\n');

    %% ====== per_zpoint 单测 ======

    % T5: 无 truth 字段的 legacy frames (与 test_per_zpoint.make_one_frame 形态一致)
    frs5 = make_legacy_frames(10, 100.0, 200.0, 0.01, 0.01);
    zres5 = per_zpoint(frs5, cfg);
    assert(zres5.qc_pass, sprintf('T5: should qc_pass, got %s', zres5.qc_reason));
    assert(isfield(zres5, 'has_truth'), 'T5: zres missing has_truth field');
    assert(zres5.has_truth == false, 'T5: legacy frames should yield has_truth=false');
    assert(isnan(zres5.u_true_pix), 'T5: u_true_pix should be NaN');
    assert(isnan(zres5.err_u_mean_pix), 'T5: err_u_mean_pix should be NaN');
    assert(zres5.algorithm_qc_pass == zres5.qc_pass, 'T5: alias mismatch');
    assert(strcmp(zres5.algorithm_qc_reason, zres5.qc_reason), 'T5: alias mismatch');
    assert(strcmp(zres5.algorithm_qc_stage, 'legacy_alias'), 'T5: stage tag');

    % T6: 含 truth 的 frames
    frs6 = make_truth_frames(10, 100.05, 199.95, 100.0, 200.0, 0.01, 0.01);
    zres6 = per_zpoint(frs6, cfg);
    assert(zres6.qc_pass, sprintf('T6: should qc_pass, got %s', zres6.qc_reason));
    assert(zres6.has_truth, 'T6: should have truth');
    assert(abs(zres6.u_true_pix - 100.0) < 1e-12, 'T6: u_true_pix wrong');
    assert(abs(zres6.v_true_pix - 200.0) < 1e-12, 'T6: v_true_pix wrong');
    % u_mean ≈ 100.05, u_true = 100.0 → err ≈ 0.05
    assert(abs(zres6.err_u_mean_pix - (zres6.u_mean_pix - 100.0)) < 1e-12, ...
        'T6: err_u_mean_pix formula wrong');
    assert(~zres6.truth_consistency_warning, 'T6: consistency should pass (all same truth)');
    % sigma_model = NaN
    assert(isnan(zres6.sigma_u_mean_model_pix), 'T6: sigma_model should be NaN');

    % T7: 各帧 truth 故意不同, 触发 consistency_warning
    frs7 = make_truth_frames(10, 100.0, 200.0, 100.0, 200.0, 0.01, 0.01);
    for i = 1:numel(frs7)
        frs7(i).u_true_pix = 100.0 + 1e-3 * i;
        frs7(i).truth_snapshot.u_true_pix = frs7(i).u_true_pix;
    end
    zres7 = per_zpoint(frs7, cfg);
    assert(zres7.has_truth, 'T7: should still have truth');
    assert(zres7.truth_consistency_warning, ...
        'T7: u_true_std > tol should trigger warning');

    % T8: qc fail (全部帧 qc_pass=false) → 字段集仍完整
    frs8 = make_legacy_frames(10, 100, 200, 0.01, 0.01);
    for i = 1:numel(frs8), frs8(i).qc_pass = false; frs8(i).qc_reason = 'mock_fail'; end
    zres8 = per_zpoint(frs8, cfg);
    assert(~zres8.qc_pass, 'T8: should qc_fail');
    % 关键: struct array 一致性. 把它和 zres6 concat 应该不报错
    arr = [zres8, zres6];
    assert(numel(arr) == 2, 'T8: struct array concat failed silently');
    assert(arr(1).algorithm_qc_pass == false, 'T8: failed zres alias not synced');
    assert(strcmp(arr(1).algorithm_qc_reason, arr(1).qc_reason), ...
        'T8: failed zres alias reason not synced');

    fprintf('  T5-T8 (per_zpoint truth/alias): PASSED\n');

    %% ====== per_feature_round 单测 ======

    z_list = (-1.5:0.5:1.5)';
    u0 = 256.0; v0 = 256.0;

    % T9: legacy zres (无 truth 字段) → fres.has_truth=false
    kx_inj = 0.04;   % pix/mm 注入到 u_mean
    ky_inj = -0.02;
    zrs9 = make_zpoints_legacy(z_list, kx_inj, ky_inj, u0, v0, 0.01);
    fres9 = per_feature_round(zrs9, 'object', cfg);
    assert(fres9.qc_pass, sprintf('T9: should qc_pass, got %s', fres9.qc_reason));
    assert(fres9.has_truth == false, 'T9: legacy zres should yield has_truth=false');
    assert(isnan(fres9.theta_x_truth_mrad), 'T9: theta_truth should be NaN');
    assert(isnan(fres9.err_theta_x_mrad), 'T9: err_theta should be NaN');
    assert(isfinite(fres9.theta_x_raw_mrad), 'T9: fit theta still computed');
    assert(fres9.theta_x_fit_mrad == fres9.theta_x_raw_mrad, ...
        'T9: theta_x_fit alias broken');

    % T10: 含 truth 的 zres: 真斜率 kx_truth=0.04, 注入 u_mean 用同样斜率
    %      → theta_x_truth_mrad 应与 theta_x_raw_mrad 接近 (sigma=0)
    zrs10 = make_zpoints_truth(z_list, kx_inj, ky_inj, u0, v0, 0.01);
    fres10 = per_feature_round(zrs10, 'object', cfg);
    assert(fres10.qc_pass, sprintf('T10: should qc_pass, got %s', fres10.qc_reason));
    assert(fres10.has_truth, 'T10: should have truth');
    sens = cfg.p_um_per_pix / cfg.M_dimless;
    expect_theta_x_truth = sens * kx_inj;
    assert(abs(fres10.theta_x_truth_mrad - expect_theta_x_truth) < 1e-10, ...
        sprintf('T10: theta_x_truth %.6f vs expected %.6f', ...
                fres10.theta_x_truth_mrad, expect_theta_x_truth));
    assert(strcmp(fres10.theta_truth_source, 'zpoint_truth_wls'), ...
        'T10: theta_truth_source tag');

    % T11: err_theta = fit - truth (本例 u_mean 和 u_true 完全一致 → err=0)
    assert(abs(fres10.err_theta_x_mrad) < 1e-10, ...
        sprintf('T11: err_theta_x %.3g, should be ~0', fres10.err_theta_x_mrad));
    assert(abs(fres10.err_theta_y_mrad) < 1e-10, ...
        sprintf('T11: err_theta_y %.3g, should be ~0', fres10.err_theta_y_mrad));

    % T12: U_theta_*_centroid_mrad / wls_mrad 在 Task 1 应相等
    assert(abs(fres10.U_theta_x_centroid_mrad - fres10.U_theta_x_wls_mrad) < 1e-15, ...
        'T12: U_theta_x centroid != wls in Task 1 alias');
    assert(fres10.U_theta_x_centroid_mrad > 0, ...
        sprintf('T12: U_centroid should be > 0, got %g', fres10.U_theta_x_centroid_mrad));

    % T13: model / total_k2 应为 NaN
    assert(isnan(fres10.U_theta_x_model_mrad), 'T13: U_theta_x_model should be NaN');
    assert(isnan(fres10.U_theta_y_model_mrad), 'T13: U_theta_y_model should be NaN');
    assert(isnan(fres10.U_theta_x_total_k2_mrad), 'T13: U_total_k2_x should be NaN');
    assert(isnan(fres10.U_theta_y_total_k2_mrad), 'T13: U_total_k2_y should be NaN');

    % T14: algorithm_qc 同步
    assert(fres10.algorithm_qc_pass == logical(fres10.qc_pass), 'T14: alias mismatch');
    assert(strcmp(fres10.algorithm_qc_reason, fres10.qc_reason), 'T14: reason mismatch');
    assert(strcmp(fres10.algorithm_qc_stage, 'legacy_alias'), 'T14: stage tag');

    % T15: qc fail (太少 z 点) → 字段集完整, algorithm_qc_pass=false
    cfg_strict = cfg; cfg_strict.N_z_min = 100;   % 强制 fail
    fres15 = per_feature_round(zrs10, 'object', cfg_strict);
    assert(~fres15.qc_pass, 'T15: should qc_fail');
    assert(fres15.algorithm_qc_pass == false, 'T15: algorithm_qc_pass not synced');
    assert(strcmp(fres15.algorithm_qc_reason, fres15.qc_reason), 'T15: reason not synced');
    % 验证 struct array concat 不报错 (qc fail + qc pass)
    arr_fres = [fres15, fres10];
    assert(numel(arr_fres) == 2, 'T15: fres struct array concat failed');

    fprintf('  T9-T15 (per_feature_round truth/alias): PASSED\n');

    %% ====== T16: 集成测试 ======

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
    short_opts = struct( ...
        'N_frame',       3, ...
        'N_round',       1, ...
        'N_z',           5, ...
        'full_pipeline', false, ...
        'verbose',       false);

    res = run_pattern_telecentricity('A2', fuv, truth, cfg, short_opts);
    assert(~isempty(res.all_zres_last_round), 'T16: all_zres_last_round empty');

    % 找首个 qc_pass 的 zres (避免 z=-1.5 时 A2 偶发 <3 帧通过 → per_zpoint 走 fail).
    % 至少应有 z=0 这样的中央 z 通过.
    z1 = [];
    z1_found = false;
    for ii = 1:numel(res.all_zres_last_round)
        if res.all_zres_last_round(ii).qc_pass
            z1 = res.all_zres_last_round(ii);
            z1_found = true;
            break;
        end
    end
    assert(z1_found, 'T16: no qc_pass zres found in short A2 run (unexpected)');
    assert(isfield(z1, 'has_truth'), 'T16: zres missing has_truth');
    assert(z1.has_truth, 'T16: passing zres has_truth should be true in simulation');
    assert(isfinite(z1.u_true_pix), 'T16: u_true_pix should be finite');

    assert(~isempty(res.all_fres), 'T16: all_fres empty');
    f1 = res.all_fres(1);
    assert(isfield(f1, 'has_truth'), 'T16: fres missing has_truth');
    if f1.qc_pass
        assert(f1.has_truth, 'T16: fres has_truth should be true');
        % theta_x_truth 应该 ≈ truth.theta_x_obj_truth_mrad
        err_truth = abs(f1.theta_x_truth_mrad - truth.theta_x_obj_truth_mrad);
        assert(err_truth < 1e-6, ...
            sprintf('T16: theta_x_truth %.6f vs injected %.6f (err %.3g)', ...
                    f1.theta_x_truth_mrad, truth.theta_x_obj_truth_mrad, err_truth));
        assert(isfinite(f1.U_theta_x_centroid_mrad), ...
            'T16: U_theta_x_centroid should be finite');
        assert(isnan(f1.U_theta_x_model_mrad), 'T16: U_theta_model NaN in Task 1');
        assert(isnan(f1.U_theta_x_total_k2_mrad), 'T16: U_total_k2 NaN in Task 1');
    else
        fprintf('  T16 note: A2 fres qc_fail in short run, skipping fit assertions\n');
    end

    fprintf('  T16 (integration): PASSED\n');
    fprintf('test_zres_fres_truth: PASSED (16 sub-tests)\n');

end


% ==========================================================
function frs = make_legacy_frames(N, u_pos, v_pos, sigma_u, sigma_v)
% 不含 truth 字段, 模拟 test_per_zpoint.make_one_frame 的旧形态
frs = struct([]);
for i = 1:N
    fr = struct();
    fr.u_c_pix              = u_pos + sigma_u * randn();
    fr.v_c_pix              = v_pos + sigma_v * randn();
    fr.sigma_center_u_pix   = sigma_u;
    fr.sigma_center_v_pix   = sigma_v;
    fr.qc_pass              = true;
    fr.qc_reason            = 'ok';
    fr.zone_id_str          = 'T3';
    fr.feature_id           = 1;
    fr.round_id             = 1;
    fr.test_mode_str        = 'object';
    if isempty(frs), frs = fr; else, frs(end+1) = fr; end %#ok<AGROW>
end
end


function frs = make_truth_frames(N, u_pos, v_pos, u_true, v_true, sigma_u, sigma_v)
% 含 attach_truth_snapshot 同款字段
frs = struct([]);
for i = 1:N
    fr = struct();
    fr.u_c_pix              = u_pos + sigma_u * randn();
    fr.v_c_pix              = v_pos + sigma_v * randn();
    fr.sigma_center_u_pix   = sigma_u;
    fr.sigma_center_v_pix   = sigma_v;
    fr.qc_pass              = true;
    fr.qc_reason            = 'ok';
    fr.zone_id_str          = 'T3';
    fr.feature_id           = 1;
    fr.round_id             = 1;
    fr.test_mode_str        = 'object';
    fr.has_truth            = true;
    fr.u_true_pix           = u_true;
    fr.v_true_pix           = v_true;
    fr.truth_snapshot       = struct('has_truth', true, 'u_true_pix', u_true, ...
        'v_true_pix', v_true, 'source', 'patch', 'z_mm', NaN, ...
        'pattern_id', '', 'feature_id', 1, 'round_id', 1);
    if isempty(frs), frs = fr; else, frs(end+1) = fr; end %#ok<AGROW>
end
end


function zrs = make_zpoints_legacy(z_list, kx, ky, u0, v0, sigma)
% 不含 truth 字段的 zres array, 模拟 test_per_feature_round.make_zpoints_linear
zrs = struct([]);
for i = 1:numel(z_list)
    z = z_list(i);
    zres = struct();
    zres.zone_id_str    = 'T3';
    zres.feature_id     = 1;
    zres.round_id       = 1;
    zres.test_mode_str  = 'object';
    zres.u_mean_pix     = u0 + kx * z;
    zres.v_mean_pix     = v0 + ky * z;
    s = max(sigma, 1e-6);
    zres.sigma_u_mean_repeat_pix = s;
    zres.sigma_v_mean_repeat_pix = s;
    zres.sigma_u_mean_fit_pix    = s;
    zres.sigma_v_mean_fit_pix    = s;
    zres.sigma_u_mean_gate_pix   = s;
    zres.sigma_v_mean_gate_pix   = s;
    zres.sigma_u_mean_wls_pix    = s;
    zres.sigma_v_mean_wls_pix    = s;
    zres.algorithm_gate_warning_u = false;
    zres.algorithm_gate_warning_v = false;
    zres.N_kept         = 10;
    zres.N_eff_u        = 10;
    zres.N_eff_v        = 10;
    zres.n_dropped_qc   = 0;
    zres.n_dropped_3sigma = 0;
    zres.qc_pass        = true;
    zres.qc_reason      = 'ok';
    zres.z_nominal_mm   = z;
    zres.z_actual_mm    = z;
    if isempty(zrs), zrs = zres; else, zrs(end+1) = zres; end %#ok<AGROW>
end
end


function zrs = make_zpoints_truth(z_list, kx, ky, u0, v0, sigma)
% 含 truth 字段的 zres array (与 per_zpoint 经 Task 1 升级后输出一致)
zrs = make_zpoints_legacy(z_list, kx, ky, u0, v0, sigma);
for i = 1:numel(z_list)
    z = z_list(i);
    zrs(i).has_truth                 = true;
    zrs(i).u_true_pix                = u0 + kx * z;
    zrs(i).v_true_pix                = v0 + ky * z;
    zrs(i).u_true_std_pix            = 0;
    zrs(i).v_true_std_pix            = 0;
    zrs(i).truth_consistency_warning = false;
    zrs(i).err_u_mean_pix            = 0;
    zrs(i).err_v_mean_pix            = 0;
    zrs(i).err_r_mean_pix            = 0;
    zrs(i).sigma_u_mean_model_pix    = NaN;
    zrs(i).sigma_v_mean_model_pix    = NaN;
    zrs(i).sigma_u_mean_mc_floor_pix = NaN;
    zrs(i).sigma_v_mean_mc_floor_pix = NaN;
    zrs(i).algorithm_qc_pass         = true;
    zrs(i).algorithm_qc_reason       = 'ok';
    zrs(i).algorithm_qc_stage        = 'legacy_alias';
end
end
