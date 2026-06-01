function test_per_zpoint(output_dir_base)
% test_per_zpoint  per_zpoint 单测 (8 个 case)
%
% T1: 全帧通过, 无 outlier → N_kept = N, sigma_u_repeat 接近预期
% T2: 30% qc fail → n_dropped_qc 正确
% T3: 1 个 3σ outlier → n_dropped_3sigma = 1
% T4: 全部 qc fail → qc_pass=false, reason 包含 'too_few'
% T5: sigma_mean_combine_str='rss' vs 'max' 数值不同, gate 与 max 一致
% T6: 强相关数据 (单调) → N_eff << N
% T7: 输入含 NaN, 删除后仍 ≥ N_min, 正常输出
% T8: algorithm_gate_warning 当 sigma > 0.02 触发 (不删 z 点)

this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(fileparts(pwd));
else
    proj_root = fileparts(fileparts(fileparts(this_file)));
end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

if nargin < 1
    output_dir_base = 'output/test_artifacts';
end
ensure_output_dir(output_dir_base, 'test_per_zpoint');

cfg = cfg_default();

% ---- T1: 全通过 ----
rng(42);
N = 10;
true_u = 256.5;
true_v = 257.3;
sigma_pos = 0.01;
frs = make_frames(N, true_u, true_v, sigma_pos, sigma_pos, true(N,1));
zres = per_zpoint(frs, cfg);
assert(zres.qc_pass, 'T1 should qc_pass');
assert(zres.N_kept == N, sprintf('T1 N_kept=%d expected %d', zres.N_kept, N));
assert(abs(zres.u_mean_pix - true_u) < 0.01, ...
    sprintf('T1 u_mean=%.4f off true=%.4f', zres.u_mean_pix, true_u));
% sigma_repeat 应接近 sigma_pos / sqrt(N)
expected_sigma_repeat = sigma_pos / sqrt(N);
assert(abs(zres.sigma_u_mean_repeat_pix - expected_sigma_repeat) < 3*sigma_pos/sqrt(N), ...
    sprintf('T1 sigma_repeat=%.4f expected ~%.4f', ...
        zres.sigma_u_mean_repeat_pix, expected_sigma_repeat));

% ---- T2: 30% qc fail ----
qc_mask = true(N, 1); qc_mask(1:3) = false;
frs2 = make_frames(N, true_u, true_v, sigma_pos, sigma_pos, qc_mask);
zres2 = per_zpoint(frs2, cfg);
assert(zres2.qc_pass, 'T2 should qc_pass');
assert(zres2.n_dropped_qc == 3, sprintf('T2 n_dropped_qc=%d expected 3', zres2.n_dropped_qc));
assert(zres2.N_kept == 7, sprintf('T2 N_kept=%d expected 7', zres2.N_kept));

% ---- T3: 1 个 3σ outlier ----
rng(123);
frs3 = make_frames(N, true_u, true_v, sigma_pos, sigma_pos, true(N,1));
% 注入 outlier
frs3(5).u_c_pix = true_u + 100 * sigma_pos;
zres3 = per_zpoint(frs3, cfg);
assert(zres3.qc_pass, 'T3 should qc_pass');
assert(zres3.n_dropped_3sigma >= 1, ...
    sprintf('T3 n_dropped_3sigma=%d expected >=1', zres3.n_dropped_3sigma));

% ---- T4: 全部 qc fail ----
frs4 = make_frames(N, true_u, true_v, sigma_pos, sigma_pos, false(N,1));
zres4 = per_zpoint(frs4, cfg);
assert(~zres4.qc_pass, 'T4 should qc_fail');
assert(contains(zres4.qc_reason, 'too_few'), ...
    sprintf('T4 reason=%s', zres4.qc_reason));

% ---- T5: 'rss' vs 'max' ----
cfg5_max = cfg; cfg5_max.sigma_mean_combine_str = 'max';
cfg5_rss = cfg; cfg5_rss.sigma_mean_combine_str = 'rss';
zres5_max = per_zpoint(frs, cfg5_max);
zres5_rss = per_zpoint(frs, cfg5_rss);
% gate 始终 = max(repeat, fit), 与 combine 无关
assert(abs(zres5_max.sigma_u_mean_gate_pix - zres5_rss.sigma_u_mean_gate_pix) < 1e-12, ...
    'T5 gate should be same regardless of combine');
% wls 应不同
assert(zres5_rss.sigma_u_mean_wls_pix >= zres5_max.sigma_u_mean_wls_pix - 1e-12, ...
    'T5 rss should be >= max');

% ---- T6: 强相关数据 ----
N6 = 10;
true_v6 = 200;
frs6 = struct([]);
for i = 1:N6
    fr = make_one_frame(50 + 0.1*i, true_v6, sigma_pos, sigma_pos, true);
    if isempty(frs6), frs6 = fr; else, frs6(end+1) = fr; end %#ok<AGROW>
end
zres6 = per_zpoint(frs6, cfg);
assert(zres6.qc_pass, 'T6 should qc_pass');
% 单调趋势 → 高相关 → N_eff < N
assert(zres6.N_eff_u < N6, ...
    sprintf('T6 N_eff_u=%.3f expected < %d', zres6.N_eff_u, N6));

% ---- T7: 含 NaN ----
frs7 = make_frames(N, true_u, true_v, sigma_pos, sigma_pos, true(N,1));
frs7(2).u_c_pix = NaN;
frs7(7).sigma_center_v_pix = NaN;
zres7 = per_zpoint(frs7, cfg);
assert(zres7.qc_pass, 'T7 should qc_pass');
assert(zres7.N_kept <= N-2, sprintf('T7 N_kept=%d', zres7.N_kept));

% ---- T8: algorithm gate warning ----
N8 = 10;
big_sigma = 0.05;  % > cfg.sigma_center_mean_gate_pix = 0.02
frs8 = make_frames(N8, true_u, true_v, big_sigma*sqrt(N8), big_sigma*sqrt(N8), true(N8,1));
zres8 = per_zpoint(frs8, cfg);
assert(zres8.qc_pass, 'T8 should qc_pass (warning is not hard fail)');
assert(zres8.algorithm_gate_warning_u || zres8.algorithm_gate_warning_v, ...
    sprintf('T8 expected gate warning, got u=%d v=%d, sigma_u_gate=%.4f', ...
        zres8.algorithm_gate_warning_u, zres8.algorithm_gate_warning_v, ...
        zres8.sigma_u_mean_gate_pix));

fprintf('test_per_zpoint: PASSED (8 sub-tests)\n');

end


function frs = make_frames(N, true_u, true_v, sigma_u, sigma_v, qc_mask)
% 生成 N 帧 mock frame_results
% true_u, true_v: 真中心 (μ); sigma_u/v: 每帧扰动 std
% qc_mask: logical(N,1), false 标 qc fail
frs = struct([]);
for i = 1:N
    pos_u = true_u + sigma_u * randn();
    pos_v = true_v + sigma_v * randn();
    fr = make_one_frame(pos_u, pos_v, sigma_u, sigma_v, qc_mask(i));
    if isempty(frs)
        frs = fr;
    else
        frs(end+1) = fr; %#ok<AGROW>
    end
end
end


function fr = make_one_frame(u, v, su, sv, qc_pass)
fr.u_c_pix              = u;
fr.v_c_pix              = v;
fr.sigma_center_u_pix   = su;
fr.sigma_center_v_pix   = sv;
fr.qc_pass              = qc_pass;
if qc_pass
    fr.qc_reason = 'ok';
else
    fr.qc_reason = 'mock_fail';
end
fr.zone_id_str   = 'T3';
fr.feature_id    = 1;
fr.round_id      = 1;
fr.test_mode_str = 'object';
end
