function test_precision_metrics(output_dir_base)
% test_precision_metrics — precision_metrics_from_zres 提取逻辑单测 (合成 zres, 秒级, Octave 可跑)
%
% 守护: 分层精度提取正确 ——
%   L1 单帧 σ_frame = σ_repeat·√N_eff;  σ_fit_frame = σ_fit_mean·√N_eff
%   L2 单Z   σ_zmean = σ_mean_wls
%   过滤 qc_fail 的 z; 保留 z 顺序。
% (run_precision_scan 编排器走真实 simulate→fit, 属 MATLAB 集成路径, 不在单测。)

if nargin < 1, output_dir_base = 'output/test_artifacts'; end %#ok<NASGU>
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = fileparts(fileparts(pwd));
else, proj_root = fileparts(fileparts(fileparts(this_file))); end
addpath(genpath(fullfile(proj_root, 'reliability')));

% T1: 3 个 qc_pass + 1 个 qc_fail (应被过滤)
zr = [mk(-1, 0.01, 0.005, 0.012, 4, true), ...
      mk( 0, 0.02, 0.004, 0.021, 9, true), ...
      mk( 1, 0.03, 0.006, 0.031, 4, true), ...
      mk( 2, NaN,  NaN,   NaN,   0, false)];
m = precision_metrics_from_zres(zr);
assert(numel(m.z_mm) == 3, sprintf('T1 应保留 3 个 qc_pass z, 得 %d', numel(m.z_mm)));
assert(isequal(m.z_mm(:)', [-1 0 1]), 'T1 z 顺序应保留');
assert(approx(m.sigma_frame_u_px(1),     0.01 * sqrt(4)), 'T1 σ_frame(经验) z=-1');
assert(approx(m.sigma_frame_u_px(2),     0.02 * sqrt(9)), 'T1 σ_frame(经验) z=0');
assert(approx(m.sigma_fit_frame_u_px(1), 0.005 * sqrt(4)), 'T1 σ_fit_frame(协方差) z=-1');
assert(approx(m.sigma_zmean_u_px(3),     0.031), 'T1 σ_zmean(单Z) z=1');

% T2: 全 qc_fail → 空
m2 = precision_metrics_from_zres(mk(0, NaN, NaN, NaN, 0, false));
assert(isempty(m2.z_mm), 'T2 全 qc_fail 应返回空');

% T3: N_eff=1 时 σ_frame == σ_repeat (不放大)
m3 = precision_metrics_from_zres(mk(0, 0.05, 0.05, 0.05, 1, true));
assert(approx(m3.sigma_frame_u_px(1), 0.05), 'T3 N_eff=1 → σ_frame=σ_repeat');

fprintf('[PASS] test_precision_metrics: L1/L2 提取 + qc 过滤 + 顺序 (3 子测)\n');
end


function z = mk(zmm, srep, sfit, swls, neff, qc)
z = struct('z_actual_mm', zmm, 'qc_pass', qc, ...
    'sigma_u_mean_repeat_pix', srep, 'sigma_v_mean_repeat_pix', srep, ...
    'sigma_u_mean_fit_pix', sfit, 'sigma_v_mean_fit_pix', sfit, ...
    'sigma_u_mean_wls_pix', swls, 'sigma_v_mean_wls_pix', swls, ...
    'N_eff_u', neff, 'N_eff_v', neff, 'N_kept', neff);
end

function t = approx(a, b)
t = abs(a - b) < 1e-9;
end
