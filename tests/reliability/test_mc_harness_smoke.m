function test_mc_harness_smoke(test_output_dir_base)
% test_mc_harness_smoke  (Task 5A) Nominal MC harness 烟测
%
% 目的: 验证 src/mc/ 4 个文件 (get_mc_preset, build_mc_jobs,
% make_mc_record_template, run_single_mc_fit, run_nominal_mc_matrix) 端到端
% 跑通, 字段集合 / 取值范围 / 确定性都符合契约. 不验拟合精度 (那是 fit 测试
% 的事), 不验 coverage (Task 5B), 不验 LUT 写盘 (Task 5C).
%
% 测试范围 (8 sub-test, 全程 < 60s on Octave):
%
%   T1  get_mc_preset 各 preset 字段 / 规模一致 + bad name 抛错
%   T2  build_mc_jobs N_total 与 preset 自洽 + 字段集合
%   T3  build_mc_jobs ray 结构 (z 内层) + 连续 phase + seed 确定性 (Step A)
%   T4  run_single_mc_fit smoke 单 fit OK + 字段集合 = 模板
%   T5  run_single_mc_fit error path 字段完整 (bad cfg 不崩)
%   T6  run_nominal_mc_matrix preset='smoke' end-to-end (2 fits)
%   T7  records struct concat 字段一致性 (preallocation OK)
%   T8  确定性: 同 seed_base 两次跑 → records 数值 bit-exact

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'mc_harness_smoke');

    cfg = cfg_default();
    % 烟测加速: A4 + 小窗口 64. A4 外环半径 25 pix, 窗口 64 已够 fit_template_center
    % 内部 type-aware 默认 (1.6 × R_outer + 5 ≈ 45) 容纳. Octave 上 ~10s/fit.
    cfg.sim_default_window_pix = 64;

    %% ===== T1: get_mc_preset =====
    mc_smoke = get_mc_preset('smoke');
    assert(mc_smoke.estimate_n_jobs == 2, ...
        sprintf('T1: smoke n_jobs=%d expected 2', mc_smoke.estimate_n_jobs));
    assert(isequal(mc_smoke.patterns, {'A4'}), 'T1: smoke pattern');
    mc_small = get_mc_preset('small');
    assert(mc_small.estimate_n_jobs == 3 * 5 * 1 * 30 * 10, ...
        sprintf('T1: small n_jobs=%d', mc_small.estimate_n_jobs));
    mc_full = get_mc_preset('full');
    assert(mc_full.estimate_n_jobs == 3 * 5 * 3 * 30 * 10, ...
        sprintf('T1: full n_jobs=%d', mc_full.estimate_n_jobs));
    threw = false;
    try, get_mc_preset('does_not_exist'); catch, threw = true; end
    assert(threw, 'T1: bad preset name should error');
    fprintf('  T1 presets:           smoke=2 small=%d full=%d  PASS\n', ...
        mc_small.estimate_n_jobs, mc_full.estimate_n_jobs);

    %% ===== T2: build_mc_jobs =====
    jobs = build_mc_jobs(mc_smoke);
    assert(numel(jobs) == 2, sprintf('T2: jobs n=%d expected 2', numel(jobs)));
    expected_fields = {'job_idx','pattern','z_mm','sigma_noise_DN', ...
                       'phase_u_pix','phase_v_pix','ray_idx','z_idx','frame_idx','seed'};
    got = fieldnames(jobs(1));
    assert(isequal(sort(got), sort(expected_fields(:))), ...
        'T2: job field set mismatch');
    fprintf('  T2 build_mc_jobs:     n_jobs=%d, fields ok  PASS\n', numel(jobs));

    %% ===== T3: ray/z/frame 结构 + 连续 phase + seed 确定性 (Step A + 多帧) =====
    mc_t3 = get_mc_preset('custom');
    mc_t3.patterns       = {'A2'};
    mc_t3.z_mm           = [-0.5, 0, 0.5];    % n_z = 3
    mc_t3.sigma_noise_DN = 0;
    mc_t3.n_seeds        = uint32(2);          % 2 rays
    mc_t3.n_frames       = uint32(2);          % 2 帧/(ray,z)
    mc_t3.seed_base      = uint32(1000);
    jobs_t3 = build_mc_jobs(mc_t3);
    assert(numel(jobs_t3) == 12, ...           % 2 ray × 3 z × 2 frame (z 内层, frame 最内)
        sprintf('T3: n_jobs=%d expected 12', numel(jobs_t3)));
    seeds = double([jobs_t3.seed]);
    assert(all(diff(seeds) == 1), 'T3: noise seeds not strictly +1');
    assert(seeds(1) == 1001, 'T3: seed = seed_base + job_idx (1-based)');
    ray = double([jobs_t3.ray_idx]);
    zix = double([jobs_t3.z_idx]);
    fix = double([jobs_t3.frame_idx]);
    assert(isequal(ray, [1 1 1 1 1 1 2 2 2 2 2 2]), 'T3: ray_idx (ray 最外)');
    assert(isequal(zix, [1 1 2 2 3 3 1 1 2 2 3 3]), 'T3: z_idx (z 内层)');
    assert(isequal(fix, [1 2 1 2 1 2 1 2 1 2 1 2]), 'T3: frame_idx (frame 最内)');
    phu = [jobs_t3.phase_u_pix];  phv = [jobs_t3.phase_v_pix];
    assert(all(phu(1:6)==phu(1)), 'T3: 同 ray 跨 z/frame 应共享 phase');
    assert(phu(1) ~= phu(7), 'T3: 跨 ray phase 应不同 (连续采样)');
    assert(phu(1) ~= phv(1), 'T3: phase u/v 应独立');
    assert(all(phu>=0 & phu<1) && all(phv>=0 & phv<1), 'T3: phase 须 ∈ [0,1)');
    jobs_t3b = build_mc_jobs(mc_t3);           % 同 seed_base 重跑
    assert(isequal([jobs_t3.phase_u_pix], [jobs_t3b.phase_u_pix]), ...
        'T3: phase 应对 seed_base 确定性可复现');
    fprintf('  T3 ray/z/frame:       12 jobs (2ray×3z×2frame) phase_u=[%.3f,%.3f] 确定+连续  PASS\n', ...
        phu(1), phu(7));

    %% ===== T4: run_single_mc_fit smoke =====
    rec = run_single_mc_fit(jobs(1), cfg);
    template = make_mc_record_template(jobs(1));
    assert(isequal(sort(fieldnames(rec)), sort(fieldnames(template))), ...
        'T4: rec field set != template');
    assert(rec.success, sprintf('T4: smoke fit failed: %s', rec.error_msg));
    assert(isfinite(rec.u_fit_pix) && isfinite(rec.v_fit_pix), ...
        'T4: u_fit/v_fit non-finite');
    assert(isempty(rec.error_id), sprintf('T4: unexpected error: %s', rec.error_id));
    fit_err = hypot(rec.e_u_pix, rec.e_v_pix);
    fprintf('  T4 single_mc_fit:     %s z=%g σ=%g  fit_err=%.4f pix elapsed=%.2fs  PASS\n', ...
        rec.pattern, rec.z_mm, rec.sigma_noise_DN, fit_err, rec.elapsed_s);

    %% ===== T5: error path (bad cfg) =====
    rec_bad = run_single_mc_fit(jobs(1), struct());   % cfg=空 → simulate 抛错
    assert(isequal(sort(fieldnames(rec_bad)), sort(fieldnames(template))), ...
        'T5: error-path field set mismatch');
    assert(~rec_bad.success, 'T5: bad cfg should not succeed');
    assert(~isempty(rec_bad.error_id), 'T5: error_id should be set');
    fprintf('  T5 error path:        rec.error_id=''%s'' fields ok  PASS\n', ...
        rec_bad.error_id);

    %% ===== T6: run_nominal_mc_matrix smoke =====
    mc_smoke.verbose = false;
    [records, summary] = run_nominal_mc_matrix(mc_smoke, cfg);
    assert(numel(records) == 2, sprintf('T6: records n=%d expected 2', numel(records)));
    assert(summary.n_jobs == 2, 'T6: summary.n_jobs');
    assert(summary.n_success == 2, ...
        sprintf('T6: summary.n_success=%d expected 2', summary.n_success));
    assert(summary.n_error == 0, ...
        sprintf('T6: summary.n_error=%d (errors: %s)', ...
            summary.n_error, records(1).error_msg));
    assert(isfield(summary, 'records_field_names'), 'T6: missing field names');
    fprintf('  T6 driver smoke:      %d/%d success, total=%.2fs  PASS\n', ...
        summary.n_success, summary.n_jobs, summary.total_elapsed_s);

    %% ===== T7: struct concat 一致 =====
    % records 是预分配的 struct array, fieldnames 应一致.
    fns_ref = fieldnames(records(1));
    for k = 2:numel(records)
        assert(isequal(fieldnames(records(k)), fns_ref), ...
            sprintf('T7: records(%d) fieldnames mismatch', k));
    end
    fprintf('  T7 field set uniform: %d fields, %d records  PASS\n', ...
        numel(fns_ref), numel(records));

    %% ===== T8: 确定性 (同种子 → bit-exact) =====
    mc_smoke.verbose = false;
    [records2, ~] = run_nominal_mc_matrix(mc_smoke, cfg);
    % 比较关键数值字段 (跳过 elapsed_s — wall-clock 抖动).
    num_fields = {'u_true_pix','v_true_pix','u_fit_pix','v_fit_pix', ...
                  'e_u_pix','e_v_pix','sigma_fit_u_pix','sigma_fit_v_pix', ...
                  'sigma_used_u_pix','sigma_used_v_pix', ...
                  'residual_rms_DN','n_iter','exitflag','sigma_psf_pix'};
    for k = 1:numel(records)
        for f = 1:numel(num_fields)
            a = records(k).(num_fields{f});
            b = records2(k).(num_fields{f});
            assert(isequaln(a, b), ...
                sprintf('T8: records(%d).%s not bit-exact', k, num_fields{f}));
        end
    end
    fprintf('  T8 determinism:       2 reruns bit-exact across %d fields  PASS\n', ...
        numel(num_fields));

    fprintf('test_mc_harness_smoke: PASSED (T1-T8)\n');

end
