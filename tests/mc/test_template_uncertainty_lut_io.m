function test_template_uncertainty_lut_io(test_output_dir_base)
% test_template_uncertainty_lut_io  (Task 5C) LUT .mat write + lookup round-trip
%
% 验证:
%   T1  write 生成 .mat + schema 正确 (entries N 元 + meta + schema_version)
%   T2  classify_acceptance Pass / LowWeight / Reject / insufficient_samples
%   T3  lookup mode='stub': cfg 默认透传 (不读 .mat)
%   T4  lookup mode='lut' + 文件不存在: warn 一次 + source='cfg_default_fallback'
%   T5  lookup mode='lut' + 文件存在 + pattern 命中 + z 精确: source='lut_file'
%   T6  lookup mode='lut' + pattern 命中 + z 最近邻 (插入位 z=0.2 → 命中 z=0)
%   T7  lookup mode='lut' + pattern 不在 LUT: fallback + warn
%   T8  cache 失效: 写新 LUT 文件后 lookup 应 reload (不返回旧值)
%   T9  end-to-end: synth records → coverage → write → lookup 与 coverage 一致
%   T10 cfg.template_uncertainty_lut_path validate (新字段非空 char)

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    out_dir = ensure_output_dir(test_output_dir_base, 'template_uncertainty_lut_io');

    cfg = cfg_default();

    %% ===== T1: write schema =====
    cov_t1 = make_synth_cov_entries({'A2', 'A4', 'B3'}, [-0.5, 0, 0.5]);   % 9 cells
    lut_path_t1 = fullfile(out_dir, 'lut_t1.mat');
    if exist(lut_path_t1, 'file'), delete(lut_path_t1); end
    lut_struct = write_template_uncertainty_lut(cov_t1, lut_path_t1);
    assert(exist(lut_path_t1, 'file') == 2, 'T1: .mat 未生成');
    assert(isstruct(lut_struct) && isfield(lut_struct, 'entries') ...
        && isfield(lut_struct, 'meta'), 'T1: lut_struct schema');
    assert(numel(lut_struct.entries) == 9, ...
        'T1: entries n=%d expected 9', numel(lut_struct.entries));
    expected_entry_fields = { ...
        'pattern','z_mm','kappa_u','kappa_v', ...
        'sigma_mc_floor_u_pix','sigma_mc_floor_v_pix', ...
        'sigma_model_u_pix','sigma_model_v_pix', ...
        'nominal_acceptance_class','acceptance_reason', ...
        'n_seeds_used', ...
        'coverage_1sigma_u','coverage_1sigma_v', ...
        'coverage_2sigma_u','coverage_2sigma_v','coverage_95_ellipse', ...
        'bias_u_pix','bias_v_pix','rmse_u_pix','rmse_v_pix','source'};
    assert(isequal(sort(fieldnames(lut_struct.entries)), sort(expected_entry_fields(:))), ...
        'T1: entry field set mismatch');
    assert(strcmp(lut_struct.meta.schema_version, '5C-v1'), ...
        'T1: schema_version mismatch');
    assert(lut_struct.meta.n_entries == 9, 'T1: meta.n_entries');
    fprintf('  T1 write schema:      9 entries + meta v=%s  PASS\n', ...
        lut_struct.meta.schema_version);

    %% ===== T2: classify_acceptance =====
    % 造 4 类: Pass / LowWeight / Reject(coverage) / Reject(insufficient)
    cov_t2 = repmat(empty_cov_entry(), 4, 1);
    cov_t2(1) = synth_cov('A2', 0, 100, 0.68, 0.69, 1.0, 1.0);   % Pass
    cov_t2(2) = synth_cov('A3', 0, 100, 0.55, 0.58, 1.3, 1.2);   % LowWeight
    cov_t2(3) = synth_cov('A4', 0, 100, 0.30, 0.32, 1.8, 1.9);   % Reject (cov < 0.5)
    cov_t2(4) = synth_cov('B3', 0,   3, 0.70, 0.70, 1.0, 1.0);   % Reject (insufficient)
    cov_t2(4).insufficient_samples = true;
    lut_path_t2 = fullfile(out_dir, 'lut_t2.mat');
    if exist(lut_path_t2, 'file'), delete(lut_path_t2); end
    ls2 = write_template_uncertainty_lut(cov_t2, lut_path_t2);
    classes = {ls2.entries.nominal_acceptance_class};
    assert(strcmp(classes{1}, 'Pass'),      'T2: entry 1 expected Pass, got %s', classes{1});
    assert(strcmp(classes{2}, 'LowWeight'), 'T2: entry 2 expected LowWeight, got %s', classes{2});
    assert(strcmp(classes{3}, 'Reject'),    'T2: entry 3 expected Reject, got %s', classes{3});
    assert(strcmp(classes{4}, 'Reject'),    'T2: entry 4 expected Reject, got %s', classes{4});
    assert(~isempty(ls2.entries(4).acceptance_reason), 'T2: reason 4 should describe insufficient');
    fprintf('  T2 classify:          [Pass, LowWeight, Reject, Reject(insuff)]  PASS\n');

    %% ===== T3: lookup mode='stub' (透传, 不读文件) =====
    clear lookup_template_uncertainty_lut;   % 清 persistent cache
    cfg_t3 = cfg;
    cfg_t3.template_uncertainty_mode = 'stub';
    lut3 = lookup_template_uncertainty_lut('A2', 0, cfg_t3);
    assert(strcmp(lut3.source, 'cfg_default'), 'T3: stub source');
    assert(abs(lut3.kappa_u - cfg.template_default_kappa) < 1e-12, 'T3: stub kappa');
    fprintf('  T3 stub mode:         source=%s κ=%.2f  PASS\n', lut3.source, lut3.kappa_u);

    %% ===== T4: lookup mode='lut' + 文件不存在 → fallback =====
    clear lookup_template_uncertainty_lut;
    cfg_t4 = cfg;
    cfg_t4.template_uncertainty_mode = 'lut';
    cfg_t4.template_uncertainty_lut_path = fullfile(out_dir, 'does_not_exist.mat');
    % 静音 warning (会被本测试捕获 source 字段)
    ws = warning('off', 'lookup_template_uncertainty_lut:lut_file_missing');
    cleanup = onCleanup(@() warning(ws));
    lut4 = lookup_template_uncertainty_lut('A2', 0, cfg_t4);
    assert(strcmp(lut4.source, 'cfg_default_fallback'), ...
        'T4: missing file fallback source=%s', lut4.source);
    fprintf('  T4 missing file:      source=%s  PASS\n', lut4.source);

    %% ===== T5: lookup mode='lut' + 命中 (使用 T1 写的 LUT) =====
    clear lookup_template_uncertainty_lut;
    cfg_t5 = cfg;
    cfg_t5.template_uncertainty_mode = 'lut';
    cfg_t5.template_uncertainty_lut_path = lut_path_t1;
    lut5 = lookup_template_uncertainty_lut('A2', 0, cfg_t5);
    assert(strcmp(lut5.source, 'lut_file'), 'T5: source=%s expected lut_file', lut5.source);
    assert(strcmp(lut5.pattern, 'A2'),      'T5: pattern');
    assert(lut5.z_mm == 0,                  'T5: z exact match');
    % cov_t1 中 A2 z=0 cell 的 std=0.05, kappa=1.0 (synthetic 默认), 故:
    assert(abs(lut5.sigma_mc_floor_u_pix - 0.05) < 1e-12, ...
        'T5: σ_mc_floor=%.6f', lut5.sigma_mc_floor_u_pix);
    fprintf('  T5 hit z=0:           source=%s κ=(%.2f,%.2f) σ_mc=(%.3f,%.3f)  PASS\n', ...
        lut5.source, lut5.kappa_u, lut5.kappa_v, ...
        lut5.sigma_mc_floor_u_pix, lut5.sigma_mc_floor_v_pix);

    %% ===== T6: 最近 z (z=0.2 → 命中 z=0; z=0.4 → 命中 z=0.5) =====
    clear lookup_template_uncertainty_lut;
    cfg_t6 = cfg_t5;
    lut6a = lookup_template_uncertainty_lut('A2', 0.2, cfg_t6);
    assert(lut6a.z_mm == 0, 'T6a: nearest expected 0, got %g', lut6a.z_mm);
    lut6b = lookup_template_uncertainty_lut('A2', 0.4, cfg_t6);
    assert(lut6b.z_mm == 0.5, 'T6b: nearest expected 0.5, got %g', lut6b.z_mm);
    lut6c = lookup_template_uncertainty_lut('A2', -1.0, cfg_t6);
    assert(lut6c.z_mm == -0.5, 'T6c: nearest expected -0.5, got %g', lut6c.z_mm);
    fprintf('  T6 nearest z:         0.2→0, 0.4→0.5, -1.0→-0.5  PASS\n');

    %% ===== T7: pattern 不在 LUT → fallback =====
    clear lookup_template_uncertainty_lut;
    cfg_t7 = cfg_t5;
    ws7 = warning('off', 'lookup_template_uncertainty_lut:pattern_missing');
    cleanup7 = onCleanup(@() warning(ws7));
    lut7 = lookup_template_uncertainty_lut('B5', 0, cfg_t7);   % B5 不在 T1 的 LUT
    assert(strcmp(lut7.source, 'cfg_default_fallback'), ...
        'T7: missing pattern fallback');
    fprintf('  T7 pattern missing:   B5 → source=%s  PASS\n', lut7.source);

    %% ===== T8: cache 失效 (写新 LUT → lookup 应 reload) =====
    clear lookup_template_uncertainty_lut;
    cfg_t8 = cfg;
    cfg_t8.template_uncertainty_mode = 'lut';
    lut_path_t8 = fullfile(out_dir, 'lut_t8.mat');
    if exist(lut_path_t8, 'file'), delete(lut_path_t8); end

    cov_v1 = make_synth_cov_entries({'A2'}, 0);
    cov_v1(1).std_u_pix = 0.05;
    cov_v1(1).std_v_pix = 0.05;
    write_template_uncertainty_lut(cov_v1, lut_path_t8);
    cfg_t8.template_uncertainty_lut_path = lut_path_t8;
    lut8a = lookup_template_uncertainty_lut('A2', 0, cfg_t8);
    assert(abs(lut8a.sigma_mc_floor_u_pix - 0.05) < 1e-12, ...
        'T8: pre-rewrite σ=%.6f expected 0.05', lut8a.sigma_mc_floor_u_pix);

    % 等 1.1s 让 mtime 增加; 覆写
    pause(1.1);
    cov_v2 = make_synth_cov_entries({'A2'}, 0);
    cov_v2(1).std_u_pix = 0.12;
    cov_v2(1).std_v_pix = 0.12;
    write_template_uncertainty_lut(cov_v2, lut_path_t8);

    lut8b = lookup_template_uncertainty_lut('A2', 0, cfg_t8);
    assert(abs(lut8b.sigma_mc_floor_u_pix - 0.12) < 1e-12, ...
        'T8: post-rewrite σ=%.6f expected 0.12 (cache stale!)', lut8b.sigma_mc_floor_u_pix);
    fprintf('  T8 cache invalidate:  pre=%.3f post=%.3f (reload OK)  PASS\n', ...
        lut8a.sigma_mc_floor_u_pix, lut8b.sigma_mc_floor_u_pix);

    %% ===== T9: end-to-end (合成 records → coverage → write → lookup) =====
    clear lookup_template_uncertainty_lut;
    rng(20260527, 'twister');
    recs = build_e2e_records('A4', 0, 100, 0.05);
    cov_e2e = compute_mc_coverage(recs);
    lut_path_t9 = fullfile(out_dir, 'lut_e2e.mat');
    write_template_uncertainty_lut(cov_e2e, lut_path_t9);
    cfg_t9 = cfg;
    cfg_t9.template_uncertainty_mode = 'lut';
    cfg_t9.template_uncertainty_lut_path = lut_path_t9;
    lut9 = lookup_template_uncertainty_lut('A4', 0, cfg_t9);
    assert(strcmp(lut9.source, 'lut_file'), 'T9: source');
    % κ ≈ 1 (因为 e ~ N(0, σ_used)), σ_mc_floor ≈ 0.05
    assert(abs(lut9.kappa_u - cov_e2e.kappa_u) < 1e-12, 'T9: κ_u round-trip');
    assert(abs(lut9.sigma_mc_floor_u_pix - cov_e2e.std_u_pix) < 1e-12, ...
        'T9: σ_mc_floor_u round-trip');
    fprintf('  T9 e2e round-trip:    κ=%.3f σ_mc=%.3f (cov.std=%.3f, cov.κ=%.3f)  PASS\n', ...
        lut9.kappa_u, lut9.sigma_mc_floor_u_pix, ...
        cov_e2e.std_u_pix, cov_e2e.kappa_u);

    %% ===== T10: cfg.template_uncertainty_lut_path validator =====
    cfg10 = cfg;
    assert(isfield(cfg10, 'template_uncertainty_lut_path'), 'T10: cfg field missing');
    assert(~isempty(cfg10.template_uncertainty_lut_path), 'T10: default empty');
    cfg10_bad = cfg10;
    cfg10_bad.template_uncertainty_lut_path = '';
    threw = false;
    try, validate_pipeline_config(cfg10_bad); catch, threw = true; end
    assert(threw, 'T10: empty path should fail validation');
    cfg10_bad2 = cfg10;
    cfg10_bad2.template_uncertainty_lut_path = 42;     % not a string
    threw2 = false;
    try, validate_pipeline_config(cfg10_bad2); catch, threw2 = true; end
    assert(threw2, 'T10: non-char path should fail validation');
    fprintf('  T10 cfg path:         default=%s, validator rejects empty/non-char  PASS\n', ...
        cfg10.template_uncertainty_lut_path);

    fprintf('test_template_uncertainty_lut_io: PASSED (T1-T10)\n');

end


% =========================================================================
function entries = make_synth_cov_entries(patterns, zs)
% 造 patterns × zs cross-product, 每 cell 默认 100 seed 用样本 std=0.05 / κ=1.0.
patterns = cellstr(patterns);
zs = zs(:).';
N = numel(patterns) * numel(zs);
entries = repmat(empty_cov_entry(), N, 1);
k = 0;
for p = 1:numel(patterns)
    for z = 1:numel(zs)
        k = k + 1;
        entries(k) = synth_cov(patterns{p}, zs(z), 100, 0.68, 0.69, 1.0, 1.0);
    end
end
end


function c = synth_cov(pat, z_mm, n, cov1u, cov1v, kappa_u, kappa_v)
c = empty_cov_entry();
c.pattern               = pat;
c.z_mm                  = z_mm;
c.n_seeds_input         = uint32(n);
c.n_seeds_used          = uint32(n);
c.insufficient_samples  = false;
c.bias_u_pix            = 0;
c.bias_v_pix            = 0;
c.std_u_pix             = 0.05;
c.std_v_pix             = 0.05;
c.rmse_u_pix            = 0.05;
c.rmse_v_pix            = 0.05;
c.mean_sigma_used_u_pix = 0.05;
c.mean_sigma_used_v_pix = 0.05;
c.coverage_1sigma_u     = cov1u;
c.coverage_1sigma_v     = cov1v;
c.coverage_2sigma_u     = 0.95;
c.coverage_2sigma_v     = 0.95;
c.kappa_u               = kappa_u;
c.kappa_v               = kappa_v;
c.mahal_method          = 'sample_cov';
c.coverage_95_ellipse   = 0.95;
c.low_obs_rate          = 0;
c.error_rate            = 0;
end


function e = empty_cov_entry()
e = struct( ...
    'pattern',                   '', ...
    'z_mm',                      0, ...
    'n_seeds_input',             uint32(0), ...
    'n_seeds_used',              uint32(0), ...
    'n_seeds_dropped_error',     uint32(0), ...
    'n_seeds_dropped_low_obs',   uint32(0), ...
    'insufficient_samples',      false, ...
    'bias_u_pix',                NaN, ...
    'bias_v_pix',                NaN, ...
    'std_u_pix',                 NaN, ...
    'std_v_pix',                 NaN, ...
    'rmse_u_pix',                NaN, ...
    'rmse_v_pix',                NaN, ...
    'mean_sigma_used_u_pix',     NaN, ...
    'mean_sigma_used_v_pix',     NaN, ...
    'coverage_1sigma_u',         NaN, ...
    'coverage_1sigma_v',         NaN, ...
    'coverage_2sigma_u',         NaN, ...
    'coverage_2sigma_v',         NaN, ...
    'kappa_u',                   NaN, ...
    'kappa_v',                   NaN, ...
    'mahal_method',              'undefined', ...
    'coverage_95_ellipse',       NaN, ...
    'low_obs_rate',              0, ...
    'error_rate',                0);
end


function recs = build_e2e_records(pat, z_mm, n, sigma)
% 造 n 条合成 record (字段与 make_mc_record_template 一致), e ~ N(0, σ).
tmpl_job = struct( ...
    'job_idx', uint32(1), 'pattern', pat, 'z_mm', z_mm, ...
    'sigma_noise_DN', 0, 'phase_u_pix', 0.5, 'phase_v_pix', 0.5, ...
    'seed', uint32(1));
tmpl = make_mc_record_template(tmpl_job);
recs = repmat(tmpl, n, 1);
for k = 1:n
    recs(k).job_idx          = uint32(k);
    recs(k).seed             = uint32(k);
    recs(k).u_true_pix       = 32.5;
    recs(k).v_true_pix       = 32.5;
    recs(k).e_u_pix          = sigma * randn();
    recs(k).e_v_pix          = sigma * randn();
    recs(k).u_fit_pix        = 32.5 + recs(k).e_u_pix;
    recs(k).v_fit_pix        = 32.5 + recs(k).e_v_pix;
    recs(k).sigma_fit_u_pix  = sigma;
    recs(k).sigma_fit_v_pix  = sigma;
    recs(k).sigma_used_u_pix = sigma;
    recs(k).sigma_used_v_pix = sigma;
    recs(k).kappa_u          = 1;
    recs(k).kappa_v          = 1;
    recs(k).success          = true;
    recs(k).low_observability = false;
    recs(k).elapsed_s        = 0;
end
end
