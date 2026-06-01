function test_ncc_initial_center(test_output_dir_base)
% test_ncc_initial_center  (Task 2) 验证 NCC 粗定位精度
%
% 测试场景:
%   - 用 simulate_feature_patch (10× supersample 仿真器) 生成已知 truth 的 patch
%   - 用 render_template_patch (4× supersample 模板) 与之 NCC 匹配
%   - 验证 NCC 误差在 checklist 退出条件内:
%       z=0, 无噪声:    NCC error < 0.2 pix
%       z=±1.5 mm, 无噪声: NCC error < 1.0 pix
%
% Sub-tests:
%   T1 A2 @ z=0, no noise           : NCC err < 0.2 pix
%   T2 A2 @ z=+0.5, no noise        : NCC err < 0.5 pix
%   T3 A2 @ z=+1.5, no noise        : NCC err < 1.0 pix
%   T4 A2 @ z=0, noise=20 DN        : NCC err < 0.3 pix (轻微放宽)
%   T5 B3 @ z=0, no noise           : NCC err < 0.2 pix
%   T6 A4 @ z=0, no noise (最小 pat): NCC err < 0.3 pix
%   T7 模板初值 (无 search radius 限制) 也能找到正确峰
%   T8 image_patch 远小于 template → ok=false, 不报错

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'ncc_initial_center');

    cfg = cfg_default();
    N = cfg.sim_default_window_pix;   % 512

    %% T1: A2 @ z=0, 无噪声
    [u_err, v_err] = run_ncc_case(cfg, 'A2', 0, 0, N);
    err = hypot(u_err, v_err);
    assert(err < 0.2, sprintf('T1: A2 @ z=0 no noise, NCC err=%.4f >= 0.2 pix', err));
    fprintf('  T1 A2 z=0 noise=0:    err=%.4f pix (< 0.2)  PASS\n', err);

    %% T2: A2 @ z=+0.5, 无噪声
    [u_err, v_err] = run_ncc_case(cfg, 'A2', 0.5, 0, N);
    err = hypot(u_err, v_err);
    assert(err < 0.5, sprintf('T2: A2 @ z=+0.5, NCC err=%.4f >= 0.5 pix', err));
    fprintf('  T2 A2 z=0.5 noise=0:  err=%.4f pix (< 0.5)  PASS\n', err);

    %% T3: A2 @ z=+1.5, 无噪声
    [u_err, v_err] = run_ncc_case(cfg, 'A2', 1.5, 0, N);
    err = hypot(u_err, v_err);
    assert(err < 1.0, sprintf('T3: A2 @ z=+1.5, NCC err=%.4f >= 1.0 pix', err));
    fprintf('  T3 A2 z=1.5 noise=0:  err=%.4f pix (< 1.0)  PASS\n', err);

    %% T4: A2 @ z=0, 含噪声 20 DN
    [u_err, v_err] = run_ncc_case(cfg, 'A2', 0, 20, N);
    err = hypot(u_err, v_err);
    assert(err < 0.3, sprintf('T4: A2 z=0 noise=20, NCC err=%.4f >= 0.3 pix', err));
    fprintf('  T4 A2 z=0 noise=20:   err=%.4f pix (< 0.3)  PASS\n', err);

    %% T5: B3 @ z=0
    [u_err, v_err] = run_ncc_case(cfg, 'B3', 0, 0, N);
    err = hypot(u_err, v_err);
    assert(err < 0.2, sprintf('T5: B3 @ z=0 noise=0, NCC err=%.4f >= 0.2 pix', err));
    fprintf('  T5 B3 z=0 noise=0:    err=%.4f pix (< 0.2)  PASS\n', err);

    %% T6: A4 (最小 pattern, R_outer=62.5μm = 25 pix)
    [u_err, v_err] = run_ncc_case(cfg, 'A4', 0, 0, N);
    err = hypot(u_err, v_err);
    assert(err < 0.3, sprintf('T6: A4 @ z=0 noise=0, NCC err=%.4f >= 0.3 pix', err));
    fprintf('  T6 A4 z=0 noise=0:    err=%.4f pix (< 0.3)  PASS\n', err);

    %% T7: search radius 大到覆盖全图, 也能稳定找峰
    specA2 = build_feature_spec('A2', cfg);
    params = make_sim_params(N/2 + 1.3, N/2 - 0.7, 0, 0);
    patch = simulate_feature_patch(specA2, params, cfg);
    sigma_psf = compute_psf_sigma(0, cfg);
    T = render_template_patch(specA2, N, N/2, N/2, sigma_psf, cfg);
    [u_ncc, v_ncc, info] = ncc_initial_center(patch.I_DN, T, ...
        N/2, N/2, N/2, N/2, struct('search_radius_pix', 200));
    err = hypot(u_ncc - patch.u_true_pix, v_ncc - patch.v_true_pix);
    assert(info.ok, sprintf('T7: NCC should ok, got reason=%s', info.fail_reason));
    assert(err < 0.3, sprintf('T7: wide-search NCC err=%.4f >= 0.3', err));
    fprintf('  T7 wide search:       err=%.4f pix (< 0.3)  PASS  peak=%.3f\n', ...
            err, info.ncc_peak);

    %% T8: template 比 image 大 → ok=false, 不崩
    big_template = ones(N + 10, N + 10);
    [u8, v8, info8] = ncc_initial_center(zeros(N, N), big_template, ...
        N/2, N/2, N/2, N/2);
    assert(~info8.ok, 'T8: should set ok=false for oversized template');
    assert(u8 == N/2 && v8 == N/2, 'T8: should return init when fail');
    assert(contains(info8.fail_reason, 'template_larger'), 'T8: wrong fail_reason');
    fprintf('  T8 template > image:  ok=false, returns init  PASS\n');

    fprintf('test_ncc_initial_center: PASSED (T1-T8)\n');

end


% ==========================================================
function [u_err, v_err] = run_ncc_case(cfg, pattern_name, z_mm, noise_DN, N)
% 用仿真器造 patch (带亚像素 truth), 用模板 NCC 找回中心, 返回 (u_fit-u_true)
spec = build_feature_spec(pattern_name, cfg);

% 真中心: 偏离几何中心 0.3-0.7 pix, 验证亚像素能力
u_true = N/2 + 0.37;
v_true = N/2 - 0.42;

params = make_sim_params(u_true, v_true, z_mm, noise_DN);
patch  = simulate_feature_patch(spec, params, cfg);

sigma_psf = compute_psf_sigma(z_mm, cfg);

% 模板中心放在 N/2 (整像素), 真中心子像素偏移由 NCC 找回
T = render_template_patch(spec, N, N/2, N/2, sigma_psf, cfg);

[u_ncc, v_ncc, info] = ncc_initial_center(patch.I_DN, T, ...
    N/2, N/2, N/2, N/2, struct('search_radius_pix', 50));

assert(info.ok, sprintf('NCC %s z=%.1f noise=%d: %s', ...
    pattern_name, z_mm, noise_DN, info.fail_reason));

u_err = u_ncc - patch.u_true_pix;
v_err = v_ncc - patch.v_true_pix;
end


function params = make_sim_params(u_true, v_true, z_mm, noise_DN)
params = struct( ...
    'u_true_pix',           u_true, ...
    'v_true_pix',           v_true, ...
    'z_defocus_mm',         z_mm, ...
    'bg_DN',                2500, ...
    'bg_tilt_u_DN_per_pix', 0, ...
    'bg_tilt_v_DN_per_pix', 0, ...
    'sigma_noise_DN',       noise_DN, ...
    'window_size_pix',      512, ...
    'seed',                 uint32(20260601));
end
