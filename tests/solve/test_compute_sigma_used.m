function test_compute_sigma_used(test_output_dir_base)
% test_compute_sigma_used  (Task 4B) sigma_used 公式 + LUT stub + cfg / validator
%
% Sub-tests (纯单元, 无仿真 → 应 < 5 秒):
%   T1 公式: 4 分量已知, max 输出 + dominant_str 正确
%   T2 dominant 各分量独立测试: κ·σ_fit / mc_floor / model / floor 各自能 dominate
%   T3 保守性: cfg.template_default_sigma_model_pix ×2 → sigma_used ≥ 2× (若 model dominate)
%   T4 sigma_fit=Inf (low_obs) → sigma_used = Inf
%   T5 lookup_template_uncertainty_lut mode='stub' 返回 cfg 默认值
%   T6 lookup mode='lut' 但 LUT 未建立 → warn + 退回 cfg 默认 (source='cfg_default_fallback')
%   T7 validate_pipeline_config 接受合法 cfg, 拒绝 kappa<=0 / sigma_model<0 / 非 finite
%   T8 fit_template_center 输出含 sigma_used_*_pix / uncertainty 字段, 数值 ≥ 0,
%      sigma_used_* ≥ sigma_center_* (max 公式保证)
%
% T8 是唯一调真实 fit 的 case, 跑一次 ~60s in Octave. T1-T7 全部纯单元.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'compute_sigma_used');

    cfg = cfg_default();

    %% ===== T1: 公式 max 输出 + dominant_str =====
    lut = make_lut(1.0, 0.01, 0.05);   % κ=1, mc=0.01, model=0.05
    [su, sv, comp] = compute_sigma_used(0.001, 0.001, lut, cfg);
    % expected: max(1*0.001, 0.01, 0.05, sigma_floor=1e-4) = 0.05 (model dominate)
    assert_close(su, 0.05, 1e-10, 'T1 su');
    assert_close(sv, 0.05, 1e-10, 'T1 sv');
    assert(strcmp(comp.u.dominant_str, 'model'), ...
        sprintf('T1: dominant should be model, got %s', comp.u.dominant_str));
    assert(strcmp(comp.v.dominant_str, 'model'), 'T1 v dominant wrong');
    fprintf('  T1 max 公式 + dominant: su=%g sv=%g dominant=%s  PASS\n', ...
        su, sv, comp.u.dominant_str);

    %% ===== T2: 4 分量分别 dominate =====
    cfg2 = cfg; cfg2.sigma_floor_pix = 1e-4;
    % (a) kappa_fit dominate: 大 σ_fit
    [s, ~, c] = compute_sigma_used(0.5, 0.5, make_lut(1.0, 0.01, 0.05), cfg2);
    assert_close(s, 0.5, 1e-10, 'T2a su');
    assert(strcmp(c.u.dominant_str, 'kappa_fit'), 'T2a dominant wrong');

    % (b) mc_floor dominate: 大 mc_floor, 小其他
    [s, ~, c] = compute_sigma_used(0.001, 0.001, make_lut(1.0, 0.2, 0.05), cfg2);
    assert_close(s, 0.2, 1e-10, 'T2b su');
    assert(strcmp(c.u.dominant_str, 'mc_floor'), 'T2b dominant wrong');

    % (c) floor dominate: 把 sigma_floor 拉到 1.0
    cfg2_floor = cfg2; cfg2_floor.sigma_floor_pix = 1.0;
    [s, ~, c] = compute_sigma_used(0.001, 0.001, make_lut(1.0, 0.01, 0.05), cfg2_floor);
    assert_close(s, 1.0, 1e-10, 'T2c su');
    assert(strcmp(c.u.dominant_str, 'floor'), 'T2c dominant wrong');

    fprintf('  T2 4 dominant 独立验证: kappa_fit / mc_floor / floor 都正确  PASS\n');

    %% ===== T3: 保守性 — 加大 sigma_model → sigma_used 跟着大 =====
    cfg3 = cfg2;
    lut_base   = make_lut(1.0, 0.01, 0.05);
    lut_bigger = make_lut(1.0, 0.01, 0.10);   % model ×2
    [s_base, ~, ~] = compute_sigma_used(0.001, 0.001, lut_base, cfg3);
    [s_big,  ~, ~] = compute_sigma_used(0.001, 0.001, lut_bigger, cfg3);
    assert(s_big > s_base + 1e-10, ...
        sprintf('T3: sigma_used (%g) should grow when sigma_model doubles from %g', ...
        s_big, s_base));
    assert_close(s_big / s_base, 2.0, 1e-6, 'T3 ratio');
    fprintf('  T3 保守性: model ×2 → sigma_used ×%.2f  PASS\n', s_big / s_base);

    %% ===== T4: sigma_fit=Inf (low_obs) → sigma_used = Inf =====
    [su4, sv4, c4] = compute_sigma_used(Inf, Inf, lut_base, cfg);
    assert(isinf(su4) && isinf(sv4), ...
        sprintf('T4: sigma_used should be Inf for sigma_fit=Inf, got (%g,%g)', su4, sv4));
    assert(strcmp(c4.u.dominant_str, 'kappa_fit'), 'T4 dominant wrong');
    fprintf('  T4 sigma_fit=Inf:      sigma_used=Inf  PASS\n');

    %% ===== T5: lookup_template_uncertainty_lut mode='stub' =====
    cfg_stub = cfg; cfg_stub.template_uncertainty_mode = 'stub';
    lut5 = lookup_template_uncertainty_lut('A2', 0.5, cfg_stub);
    assert_close(lut5.kappa_u, cfg.template_default_kappa, 1e-12, 'T5 kappa');
    assert_close(lut5.sigma_mc_floor_u_pix, cfg.template_default_sigma_mc_floor_pix, 1e-12, 'T5 mc');
    assert_close(lut5.sigma_model_u_pix, cfg.template_default_sigma_model_pix, 1e-12, 'T5 model');
    assert(strcmp(lut5.source, 'cfg_default'), 'T5 source wrong');
    assert(strcmp(lut5.pattern, 'A2') && lut5.z_mm == 0.5, 'T5 透传错');
    fprintf('  T5 LUT mode=stub:      κ=%.3f mc=%.4f model=%.4f source=cfg_default  PASS\n', ...
        lut5.kappa_u, lut5.sigma_mc_floor_u_pix, lut5.sigma_model_u_pix);

    %% ===== T6: lookup mode='lut' 但 LUT 未建立 → fallback =====
    cfg_lut = cfg; cfg_lut.template_uncertainty_mode = 'lut';
    last_warn = lastwarn();
    lastwarn('');  % reset
    warning('off', 'lookup_template_uncertainty_lut:lut_file_missing');  % 静默断言期间
    lut6 = lookup_template_uncertainty_lut('A2', 0, cfg_lut);
    warning('on', 'lookup_template_uncertainty_lut:lut_file_missing');
    lastwarn(last_warn);
    assert(strcmp(lut6.source, 'cfg_default_fallback'), ...
        sprintf('T6: source should be cfg_default_fallback, got %s', lut6.source));
    fprintf('  T6 LUT mode=lut(未建): source=%s  PASS\n', lut6.source);

    %% ===== T7: validate_pipeline_config 接受 / 拒绝 =====
    cfg_ok = cfg;
    try, validate_pipeline_config(cfg_ok); catch ME
        error('T7a: default cfg should pass validation: %s', ME.message);
    end

    % 拒绝 kappa <= 0
    cfg_bad = cfg; cfg_bad.template_default_kappa = 0;
    threw = false;
    try, validate_pipeline_config(cfg_bad); catch ME, threw = true; end
    assert(threw, 'T7b: kappa=0 should fail');

    % 拒绝 sigma_model < 0
    cfg_bad = cfg; cfg_bad.template_default_sigma_model_pix = -0.01;
    threw = false;
    try, validate_pipeline_config(cfg_bad); catch ME, threw = true; end
    assert(threw, 'T7c: sigma_model<0 should fail');

    % 拒绝 mc_floor=NaN
    cfg_bad = cfg; cfg_bad.template_default_sigma_mc_floor_pix = NaN;
    threw = false;
    try, validate_pipeline_config(cfg_bad); catch ME, threw = true; end
    assert(threw, 'T7d: mc_floor=NaN should fail');

    % 删字段 → fail
    cfg_bad = cfg; cfg_bad = rmfield(cfg_bad, 'template_default_kappa');
    threw = false;
    try, validate_pipeline_config(cfg_bad); catch ME, threw = true; end
    assert(threw, 'T7e: missing kappa field should fail');

    fprintf('  T7 validator:          OK + 4 invalid cases rejected  PASS\n');

    %% ===== T8: fit_template_center 字段接入 (单次仿真) =====
    N = cfg.sim_default_window_pix;
    spec = build_feature_spec('A2', cfg);
    params = struct( ...
        'u_true_pix',           N/2 + 0.37, ...
        'v_true_pix',           N/2 - 0.42, ...
        'z_defocus_mm',         0, ...
        'bg_DN',                2500, ...
        'bg_tilt_u_DN_per_pix', 0, ...
        'bg_tilt_v_DN_per_pix', 0, ...
        'sigma_noise_DN',       20, ...
        'window_size_pix',      N, ...
        'seed',                 uint32(20260526));
    patch = simulate_feature_patch(spec, params, cfg);
    res = fit_template_center(patch.I_DN, spec, N/2, N/2, 0, cfg);

    assert(isfield(res, 'sigma_used_u_pix'), 'T8: missing sigma_used_u_pix');
    assert(isfield(res, 'sigma_used_v_pix'), 'T8: missing sigma_used_v_pix');
    assert(isfield(res, 'uncertainty'),       'T8: missing uncertainty');
    assert(res.sigma_used_u_pix >= 0, 'T8: sigma_used_u_pix must be >= 0');
    assert(res.sigma_used_v_pix >= 0, 'T8: sigma_used_v_pix must be >= 0');
    % sigma_used ≥ raw sigma_center (max 公式必然)
    assert(res.sigma_used_u_pix >= res.sigma_center_u_pix * 0.999, ...
        sprintf('T8: sigma_used_u (%g) should >= sigma_center_u (%g)', ...
        res.sigma_used_u_pix, res.sigma_center_u_pix));
    assert(res.sigma_used_v_pix >= res.sigma_center_v_pix * 0.999, ...
        sprintf('T8: sigma_used_v (%g) should >= sigma_center_v (%g)', ...
        res.sigma_used_v_pix, res.sigma_center_v_pix));
    assert(isfield(res.uncertainty, 'u') && isfield(res.uncertainty.u, 'dominant_str'), ...
        'T8: uncertainty.u.dominant_str missing');
    fprintf('  T8 fit接入: sigma_center_u=%.5f sigma_used_u=%.5f dominant=%s  PASS\n', ...
        res.sigma_center_u_pix, res.sigma_used_u_pix, res.uncertainty.u.dominant_str);

    fprintf('test_compute_sigma_used: PASSED (T1-T8)\n');

end


% ==========================================================
function lut = make_lut(kappa, mc, model)
lut = struct( ...
    'pattern',                  'test', ...
    'z_mm',                     0, ...
    'kappa_u',                  kappa, ...
    'kappa_v',                  kappa, ...
    'sigma_mc_floor_u_pix',     mc, ...
    'sigma_mc_floor_v_pix',     mc, ...
    'sigma_model_u_pix',        model, ...
    'sigma_model_v_pix',        model, ...
    'nominal_acceptance_class', 'unknown', ...
    'source',                   'test_synthetic');
end


function assert_close(a, b, tol, label)
if ~(abs(a - b) < tol)
    error('%s: |%.6g - %.6g| = %.6g >= %.6g', label, a, b, abs(a-b), tol);
end
end
