function out = run_precision_repeat(pattern, cfg, opts)
% run_precision_repeat  (T0) 多 seed 重复同一条件 → 给 θ̂/σθ/bias 的 均值±标准误 (置信区间)
%
% 精度扫描是单次实现; 本函数同条件换 n_seeds 个独立噪声/相位实现, 统计 θ̂ 散布,
% 给现有数字加误差棒。与 run_nominal_validation 互补: 后者验 U 诚实性(κ), 本函数给 θ̂ 的 CI。
%
% 用法 (MATLAB+parfor):
%   out = run_precision_repeat('A2', cfg, struct('n_seeds',12));
% opts: .n_seeds(默认12) .N_frame .z_list .sigma_noise_DN
%       .truth_theta_x_mrad/.._y .seed_base .use_parfor(默认true)
%
% 输出 out: pattern / n_ok / n_seeds /
%   theta_x_mean_mrad · theta_x_std_mrad · theta_x_se_mrad · ci95_theta_x_mrad
%   bias_x_mrad (= mean θ̂ − truth) · sigma_theta_x_mean_mrad (报告 σθ 均值, 对照实测 std)
%   (y 同) · theta_x_all / qc_all (原始)

if nargin<2 || isempty(cfg), cfg = cfg_default(); end
if nargin<3, opts = struct(); end
n        = getf(opts,'n_seeds',12);
N_frame  = getf(opts,'N_frame',cfg.N_frame);
z_list   = getf(opts,'z_list',cfg.z_nominal_mm); z_list = z_list(:)';
noise    = getf(opts,'sigma_noise_DN',cfg.sim_default_sigma_noise_DN);
thx_true = getf(opts,'truth_theta_x_mrad',0);
thy_true = getf(opts,'truth_theta_y_mrad',0);
seed0    = double(getf(opts,'seed_base',cfg.run_seed));
use_par  = getf(opts,'use_parfor',true);

cfg_run = cfg; cfg_run.z_nominal_mm = z_list; cfg_run.sim_default_sigma_noise_DN = noise;
uc = getf(cfg,'sensor_center_u_pix',2560); vc = getf(cfg,'sensor_center_v_pix',2560);
field_uv = struct('u_sensor_pix',uc,'v_sensor_pix',vc,'field_id',0);
truth = struct('theta_x_obj_truth_mrad',thx_true,'theta_y_obj_truth_mrad',thy_true, ...
               'stage_apparent_x_mrad',0,'stage_apparent_y_mrad',0,'test_mode_str','object');
seeds = seed0 + (0:n-1)*100003;   % 互不重叠
Nz = numel(z_list);

thx=nan(n,1); thy=nan(n,1); sthx=nan(n,1); sthy=nan(n,1); ok=false(n,1);
if use_par
    parfor s=1:n
        [thx(s),thy(s),sthx(s),sthy(s),ok(s)] = one_run(pattern,field_uv,truth,cfg_run,N_frame,Nz,seeds(s));
    end
else
    for s=1:n
        [thx(s),thy(s),sthx(s),sthy(s),ok(s)] = one_run(pattern,field_uv,truth,cfg_run,N_frame,Nz,seeds(s));
    end
end

m = ok; nok = sum(m);
out = struct('pattern',pattern,'n_seeds',n,'n_ok',nok, ...
             'theta_x_all',thx,'theta_y_all',thy,'qc_all',ok);
if nok >= 2
    out.theta_x_mean_mrad = mean(thx(m)); out.theta_x_std_mrad = std(thx(m)); out.theta_x_se_mrad = std(thx(m))/sqrt(nok);
    out.theta_y_mean_mrad = mean(thy(m)); out.theta_y_std_mrad = std(thy(m)); out.theta_y_se_mrad = std(thy(m))/sqrt(nok);
    out.bias_x_mrad = mean(thx(m)) - thx_true; out.bias_y_mrad = mean(thy(m)) - thy_true;
    out.sigma_theta_x_mean_mrad = mean(sthx(m)); out.sigma_theta_y_mean_mrad = mean(sthy(m));
    out.ci95_theta_x_mrad = 1.96*out.theta_x_se_mrad;
else
    out.theta_x_mean_mrad=NaN; out.theta_x_se_mrad=NaN; out.theta_x_std_mrad=NaN;
    out.bias_x_mrad=NaN; out.sigma_theta_x_mean_mrad=NaN;
end
fprintf('[repeat] %-3s: n_ok=%d/%d  θx=%.4f ± %.4f(SE)  bias=%+.4f  std(θ̂)=%.4f  mean(σθ)=%.4f mrad\n', ...
    pattern, nok, n, gv(out,'theta_x_mean_mrad'), gv(out,'theta_x_se_mrad'), ...
    gv(out,'bias_x_mrad'), gv(out,'theta_x_std_mrad'), gv(out,'sigma_theta_x_mean_mrad'));
end


% ---- helpers ----
function [tx,ty,sx,sy,ok] = one_run(pattern,field_uv,truth,cfg_run,N_frame,Nz,seed)
ropts = struct('N_frame',N_frame,'N_z',Nz,'N_z_min',min(3,Nz),'seed_base',seed, ...
               'viz_level','low','full_pipeline',false,'verbose',false);
ws = warning('off','wls_qr_fit:large_chi2'); %#ok<NASGU>
res = run_pattern_telecentricity(pattern,field_uv,truth,cfg_run,ropts);
warning('on','wls_qr_fit:large_chi2');
tx=NaN; ty=NaN; sx=NaN; sy=NaN; ok=false;
if isfield(res,'qc_pass') && res.qc_pass
    tx=res.theta_x_recovered_mrad; ty=res.theta_y_recovered_mrad;
    sx=res.sigma_theta_x_mrad;     sy=res.sigma_theta_y_mrad; ok=true;
end
end

function v = getf(s,f,d), if isfield(s,f)&&~isempty(s.(f)), v=s.(f); else, v=d; end, end
function v = gv(s,f), if isfield(s,f), v=s.(f); else, v=NaN; end, end
