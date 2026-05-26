function test_run_pattern_template_shadow(test_output_dir_base)
% test_run_pattern_template_shadow  (Task 3 shadow 接入) 验证 cfg.estimator_mode
%   != 'legacy' 时 template fit 挂到 fr.diagnostics.template, 且 legacy 主结果
%   bit-exact 不变.
%
% Sub-tests:
%   T1  legacy A2 跑通: frame_results 顶层字段都在, fr.diagnostics 无 .template
%   T2  shadow A2 跑通: fr.diagnostics.template 存在, 含 u_fit_pix/v_fit_pix/success
%   T3  bit-exact: legacy 与 shadow 所有 fr 顶层字段 isequaln (含 NaN)
%   T4  bit-exact: legacy 与 shadow 顶层 res 字段 isequaln (theta_x_recovered_mrad
%       / summary / qc_pass / ... 全部不变)
%   T5  primary 模式: 同 shadow (Task 3 阶段不替换主结果, HANDOFF §4.5)
%   T6  helper 单独调用 (legacy): no-op, fr 完全不变 (含 diagnostics)
%   T7  helper 单独调用 (shadow + 极小 patch): 优雅降级 / try/catch 兜底, 不论
%       fit_template_center 成功还是失败, fr.diagnostics.template 都存在且
%       不会让 legacy 流程崩溃
%
% 设计:
%   N_frame=2, N_z=3 极简加速 (~10s in MATLAB), 仅验证不破坏 + 字段挂载.
%   不验证 template fit 精度 — 那是 test_fit_template_center 的事.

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
    ensure_output_dir(test_output_dir_base, 'run_pattern_template_shadow');

    cfg_legacy = cfg_default();
    truth = struct( ...
        'theta_x_obj_truth_mrad', 0.10, ...
        'theta_y_obj_truth_mrad', 0.00, ...
        'stage_apparent_x_mrad',  0.00, ...
        'stage_apparent_y_mrad',  0.00, ...
        'test_mode_str',          'object');
    fast_opts = struct( ...
        'N_frame',              2, ...
        'N_round',              1, ...
        'N_z',                  3, ...
        'full_pipeline',        true, ...
        'return_frame_results', true, ...
        'verbose',              false);

    fuv = struct( ...
        'u_sensor_pix', cfg_legacy.sensor_center_u_pix, ...
        'v_sensor_pix', cfg_legacy.sensor_center_v_pix, ...
        'field_id',     2);

    %% ===== T1: legacy 跑通, fr.diagnostics 无 .template =====
    res_legacy = run_pattern_telecentricity('A2', fuv, truth, cfg_legacy, fast_opts);
    assert(isfield(res_legacy, 'all_frame_results'), 'T1: missing all_frame_results');
    n_fr = numel(res_legacy.all_frame_results);
    assert(n_fr >= 2, sprintf('T1: expected >=2 frames, got %d', n_fr));
    fr0 = res_legacy.all_frame_results(1);
    assert(isfield(fr0, 'diagnostics'), 'T1: fr.diagnostics missing');
    assert(~isfield(fr0.diagnostics, 'template'), ...
        'T1: legacy mode must NOT add diagnostics.template');
    fprintf('  T1 legacy A2:          %d frames, no diagnostics.template  PASS\n', n_fr);

    %% ===== T2: shadow 跑通, fr.diagnostics.template 存在 =====
    cfg_shadow = cfg_legacy;
    cfg_shadow.estimator_mode = 'template_shadow';
    res_shadow = run_pattern_telecentricity('A2', fuv, truth, cfg_shadow, fast_opts);
    assert(numel(res_shadow.all_frame_results) == n_fr, ...
        sprintf('T2: shadow frame count differs (%d vs %d)', ...
        numel(res_shadow.all_frame_results), n_fr));
    fr_s0 = res_shadow.all_frame_results(1);
    assert(isfield(fr_s0.diagnostics, 'template'), ...
        'T2: shadow mode must add diagnostics.template');
    tpl = fr_s0.diagnostics.template;
    required_tpl_fields = {'success', 'u_fit_pix', 'v_fit_pix'};
    for k = 1:numel(required_tpl_fields)
        assert(isfield(tpl, required_tpl_fields{k}), ...
            sprintf('T2: diagnostics.template missing field %s', required_tpl_fields{k}));
    end
    fprintf('  T2 shadow A2:          template attached, success=%d u=%.3f v=%.3f  PASS\n', ...
        tpl.success, tpl.u_fit_pix, tpl.v_fit_pix);

    %% ===== T3: 所有 fr 顶层字段 bit-exact =====
    assert_frame_results_top_bit_exact(res_legacy.all_frame_results, ...
                                       res_shadow.all_frame_results);
    fprintf('  T3 fr top-level fields: legacy == shadow bit-exact (n=%d frames)  PASS\n', n_fr);

    %% ===== T4: 顶层 res 字段 bit-exact =====
    assert_res_top_bit_exact(res_legacy, res_shadow);
    fprintf('  T4 res top-level:      theta/summary/qc_* legacy == shadow  PASS\n');

    %% ===== T5: primary 模式 (Task 3 阶段同 shadow) =====
    cfg_primary = cfg_legacy;
    cfg_primary.estimator_mode = 'template_primary';
    cfg_primary.template_primary_patterns = {'A2'};
    res_primary = run_pattern_telecentricity('A2', fuv, truth, cfg_primary, fast_opts);
    assert(isfield(res_primary.all_frame_results(1).diagnostics, 'template'), ...
        'T5: primary mode also attaches template');
    % primary 此阶段仍然不替换主结果, 应 bit-exact 等于 legacy
    assert_res_top_bit_exact(res_legacy, res_primary);
    assert_frame_results_top_bit_exact(res_legacy.all_frame_results, ...
                                       res_primary.all_frame_results);
    fprintf('  T5 primary A2:         template attached, main result unchanged (Task 4 才替换)  PASS\n');

    %% ===== T6: helper legacy 模式 no-op =====
    fr_in = make_dummy_fr();
    patch_dummy = struct('I_DN', uint16(zeros(64,64)));
    spec_dummy  = build_feature_spec('A2', cfg_legacy);
    fr_out = attach_template_shadow_fit(fr_in, patch_dummy, spec_dummy, cfg_legacy, ...
                                         0, 32, 32);
    assert(isequaln(fr_in, fr_out), 'T6: legacy mode must be identity on fr');
    fprintf('  T6 helper legacy:      no-op identity  PASS\n');

    %% ===== T7: helper shadow + 极小 patch → 不崩 (try/catch + NCC 降级兜底) =====
    cfg_bad = cfg_legacy;
    cfg_bad.estimator_mode = 'template_shadow';
    % 极小 patch (8×8) 远小于默认 NCC 模板, 通过 NCC 降级 + fit 兜底验证
    % 整条 path 不会让 legacy 流程崩溃
    bad_patch = struct('I_DN', uint16(2500 * ones(8, 8)));
    fr_bad_in = make_dummy_fr();
    fr_bad_out = attach_template_shadow_fit(fr_bad_in, bad_patch, spec_dummy, ...
                                             cfg_bad, 0, 4, 4);
    assert(isfield(fr_bad_out.diagnostics, 'template'), ...
        'T7: bad patch path must still produce diagnostics.template stub');
    tpl_bad = fr_bad_out.diagnostics.template;
    assert(islogical(tpl_bad.success) || isnumeric(tpl_bad.success), ...
        'T7: template.success must be logical/numeric');
    fprintf('  T7 helper shadow err:  template.success=%d (graceful degrade)  PASS\n', ...
        tpl_bad.success);

    fprintf('test_run_pattern_template_shadow: PASSED (T1-T7)\n');

end


% ==========================================================
function assert_frame_results_top_bit_exact(a, b)
% 比较 frame_results 两个 struct array 顶层字段 bit-exact (含 NaN).
% diagnostics 字段单独处理: 比较其除 .template 外的子字段.
assert(numel(a) == numel(b), ...
    sprintf('frame count differ: %d vs %d', numel(a), numel(b)));
fn_a = fieldnames(a);
fn_b = fieldnames(b);
assert(isequal(sort(fn_a), sort(fn_b)), ...
    sprintf('top-level field set differs.\n a: %s\n b: %s', ...
    strjoin(sort(fn_a), ','), strjoin(sort(fn_b), ',')));
for i = 1:numel(a)
    for k = 1:numel(fn_a)
        name = fn_a{k};
        va = a(i).(name);
        vb = b(i).(name);
        if strcmp(name, 'diagnostics')
            % diagnostics: 比较除 .template 外字段
            vb_strip = vb;
            if isfield(vb_strip, 'template')
                vb_strip = rmfield(vb_strip, 'template');
            end
            assert(isequaln(va, vb_strip), ...
                sprintf('frame %d diagnostics differs (excluding .template)', i));
        else
            assert(isequaln(va, vb), ...
                sprintf('frame %d field %s differs: a=%s b=%s', ...
                i, name, dump_short(va), dump_short(vb)));
        end
    end
end
end


function assert_res_top_bit_exact(ra, rb)
% 比较 res 顶层字段 bit-exact, 跳过:
%   - all_frame_results (单独由 assert_frame_results_top_bit_exact 验)
%   - elapsed_s (wall-clock, 本来就不同)
% summary 字段单独处理: 剥离 cfg_snapshot (含 estimator_mode 本来就不同) 和
% timestamp (datetime('now') 每次不同), 再比较剩余字段.
%
% 双向 fieldname 校验: 防止 shadow 意外**新增**顶层 res 字段被漏检.
fn_a = fieldnames(ra);
fn_b = fieldnames(rb);
assert(isequal(sort(fn_a), sort(fn_b)), ...
    sprintf('res top-level field set differs.\n a: %s\n b: %s', ...
    strjoin(sort(fn_a), ','), strjoin(sort(fn_b), ',')));

skip = {'all_frame_results', 'elapsed_s'};
for k = 1:numel(fn_a)
    name = fn_a{k};
    if any(strcmp(name, skip)), continue; end
    va = ra.(name);
    vb = rb.(name);
    if strcmp(name, 'summary') && isstruct(va) && isstruct(vb) && ~isempty(va)
        % 剥离 cfg_snapshot / timestamp 后比较
        va_strip = strip_summary_volatile(va);
        vb_strip = strip_summary_volatile(vb);
        assert(isequaln(va_strip, vb_strip), ...
            'res field summary differs (after stripping cfg_snapshot/timestamp)');
    else
        assert(isequaln(va, vb), ...
            sprintf('res field %s differs: a=%s b=%s', ...
            name, dump_short(va), dump_short(vb)));
    end
end
end


function s = strip_summary_volatile(s)
% 剥离 summary 里跟 cfg/时间相关的非算法字段, 留下纯算法输出.
for nm = {'cfg_snapshot', 'timestamp'}
    if isfield(s, nm{1})
        s = rmfield(s, nm{1});
    end
end
end


function s = dump_short(v)
if isnumeric(v) && isscalar(v)
    s = sprintf('%.6g', v);
elseif ischar(v)
    s = sprintf('"%s"', v);
elseif islogical(v) && isscalar(v)
    s = sprintf('%d', v);
elseif isstruct(v)
    s = sprintf('<struct %s>', strjoin(fieldnames(v), ','));
else
    s = sprintf('<%s %s>', class(v), mat2str(size(v)));
end
end


function fr = make_dummy_fr()
fr = struct( ...
    'u_c_pix',            123.45, ...
    'v_c_pix',            234.56, ...
    'sigma_center_u_pix', 0.01, ...
    'sigma_center_v_pix', 0.02, ...
    'qc_pass',            true, ...
    'qc_reason',          'ok', ...
    'diagnostics',        struct('bg_info', struct('failed', false)));
end
