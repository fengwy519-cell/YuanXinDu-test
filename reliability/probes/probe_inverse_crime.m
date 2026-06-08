function out = probe_inverse_crime(probe_opts)
% probe_inverse_crime  (Task 5E 探针 1) A3/A4 偏置归因: 模型失配 vs 优化器 pixel-locking
%
% 用法 (项目根目录, Octave/MATLAB):
%   probe_inverse_crime();
%   out = probe_inverse_crime(struct('patterns', {{'A4','A3'}}, 'noise_DN', 0));
%
% 背景 (见 docs/archive/TASK5_DIAGNOSIS_AND_PLAN.md §2.1 / §6 探针1):
%   诊断显示 A3/A4 在 phase=0.25/0.75 处有随 |z| 增大的系统偏置
%   (A4 ph=0.25: z=0→+0.013, z=±0.5→+0.05, z=±1.5→+0.135 pix), phase=0.50 干净.
%   两种机制候选:
%     (H1 模型失配) fit 前向模型保真度不足: 模板 aa=4 + conv2 ≠ 仿真器 oversample=10.
%                   优化器把"稍不准的模板"正确拟合上去 → 系统偏置, 但优化器本身无偏.
%     (H2 优化器)   NCC/LM 自身 pixel-locking: 即使图像由 fit 自己的模型生成也偏置.
%
% 方法 (inverse crime):
%   对同一 (pattern, z, phase, noise), 生成两张测试图各拟合一次, 对比 bias:
%     (i)  sim_os10 : simulate_feature_patch  (oversample=10 + imgaussfilt + 10×降采样)
%     (ii) ic_aa4   : render_template_patch (aa=4 + conv2, 与 fit 前向模型完全相同),
%                     1-T 转亮度后用同一 add_background_and_noise 映射成 DN.
%   两者唯一区别 = 渲染保真度. fit 用默认 opts(max_iter=30) 充分收敛, 排除"收敛不足"混淆.
%
% 判读:
%   - ic_aa4 |bias| → 0 而 sim_os10 |bias| 显著 → 证 H1 (模型失配), 优化器无偏.
%       → Step A (连续 phase) + 把失配纳入 σ_model 即可, 不必改优化器.
%   - ic_aa4 |bias| 仍显著 → 证 H2 (优化器 pixel-locking).
%       → 需改 ncc_initial_center 亚像素 / LM refine.
%
% 输出 out: struct array, 每行一个 (pattern,z,phase) × {sim,ic} 的结果 + 末尾 verdict.

% ---------- 路径 ----------
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = pwd; else, proj_root = fileparts(fileparts(this_file)); end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image; catch, end
    try, pkg load optim;  catch, end
    addpath(fullfile(proj_root, 'octave_compat'), '-begin');
end

% ---------- 选项 ----------
if nargin < 1 || isempty(probe_opts), probe_opts = struct(); end
if ~isfield(probe_opts, 'patterns'),  probe_opts.patterns  = {'A4', 'A3'}; end
if ~isfield(probe_opts, 'z_list'),    probe_opts.z_list    = [0, 0.5, 1.5]; end
if ~isfield(probe_opts, 'phase_list'),probe_opts.phase_list= [0.25, 0.50];  end
if ~isfield(probe_opts, 'noise_DN'),  probe_opts.noise_DN  = 0;   end   % 0 = 确定性 bias
if ~isfield(probe_opts, 'seed'),      probe_opts.seed      = uint32(777); end

cfg = cfg_default();
N   = cfg.sim_default_window_pix;

w_state = warning('off', 'all');   % 探针: 静音内层 QR singular 等良性告警
cleanup = onCleanup(@() warning(w_state));

fprintf('\n================================================================\n');
fprintf('  探针 1: inverse-crime (A3/A4 偏置归因)  noise=%g DN\n', probe_opts.noise_DN);
fprintf('================================================================\n');
fprintf('  sim_os10 = 仿真器 oversample=10 ; ic_aa4 = fit 自身 aa=4 前向模型\n');
fprintf('  bias = fit_center - true_center (pix). |z|>=1 时 σ_PSF 大, 渲染较慢.\n\n');
fprintf('%-3s %+5s %6s %-9s   %+9s %+9s   %9s   %8s %6s\n', ...
    'pat','z','phase','render','bias_u','bias_v','|bias|','sig_fit','succ');
fprintf('----------------------------------------------------------------------------------\n');

rows = struct('pattern',{},'z_mm',{},'phase',{},'render',{}, ...
              'bias_u',{},'bias_v',{},'bias_abs',{},'sigma_fit_u',{},'success',{});

for ip = 1:numel(probe_opts.patterns)
  pat  = probe_opts.patterns{ip};
  spec = build_feature_spec(pat, cfg);
  for iz = 1:numel(probe_opts.z_list)
    z = probe_opts.z_list(iz);
    for ih = 1:numel(probe_opts.phase_list)
      ph = probe_opts.phase_list(ih);
      u_true = N/2 + ph;  v_true = N/2 + ph;
      params = struct('u_true_pix',u_true,'v_true_pix',v_true,'z_defocus_mm',z, ...
        'bg_DN',cfg.sim_default_bg_DN,'bg_tilt_u_DN_per_pix',0,'bg_tilt_v_DN_per_pix',0, ...
        'sigma_noise_DN',probe_opts.noise_DN,'window_size_pix',N,'seed',uint32(probe_opts.seed));

      patch_sim = simulate_feature_patch(spec, params, cfg);
      patch_ic  = local_make_ic_patch(spec, params, cfg);

      for which = {'sim_os10','ic_aa4'}
        tag = which{1};
        if strcmp(tag,'sim_os10'), I = patch_sim.I_DN; else, I = patch_ic.I_DN; end
        res = fit_template_center(I, spec, N/2, N/2, z, cfg, struct());  % 默认 opts, 充分收敛
        bu = res.u_fit_pix - u_true;  bv = res.v_fit_pix - v_true;
        ba = hypot(bu, bv);
        fprintf('%-3s %+5.2f %6.2f %-9s   %+9.4f %+9.4f   %9.4f   %8.4g %6d\n', ...
            pat, z, ph, tag, bu, bv, ba, res.sigma_center_u_pix, res.success);
        rows(end+1) = struct('pattern',pat,'z_mm',z,'phase',ph,'render',tag, ...
            'bias_u',bu,'bias_v',bv,'bias_abs',ba,'sigma_fit_u',res.sigma_center_u_pix, ...
            'success',res.success); %#ok<AGROW>
      end
    end
    fprintf('\n');
  end
end

% ---------- 判读 ----------
% 焦点 cell: phase=0.25 且 |z|>=0.5 (诊断里 bias 最大处)
foc = arrayfun(@(r) abs(r.phase-0.25)<1e-9 && abs(r.z_mm)>=0.5, rows);
sim_focus = rows(foc & strcmp({rows.render},'sim_os10'));
ic_focus  = rows(foc & strcmp({rows.render},'ic_aa4'));
mean_sim = mean(abs([sim_focus.bias_abs]));
mean_ic  = mean(abs([ic_focus.bias_abs]));
ratio    = mean_ic / max(eps, mean_sim);

fprintf('================================================================\n');
fprintf('  判读 (焦点 cell: phase=0.25, |z|>=0.5)\n');
fprintf('----------------------------------------------------------------\n');
fprintf('  mean |bias|  sim_os10 = %.4f pix\n', mean_sim);
fprintf('  mean |bias|  ic_aa4   = %.4f pix\n', mean_ic);
fprintf('  ic / sim 比值          = %.3f\n', ratio);
fprintf('\n');
if ratio < 0.25
  fprintf('  结论: ic_aa4 偏置 << sim_os10 → 支持 H1 (模型失配 aa4≠os10),\n');
  fprintf('        优化器无偏. → Step A (连续 phase) + 把失配纳入 σ_model 即可.\n');
elseif ratio > 0.6
  fprintf('  结论: ic_aa4 偏置仍显著 → 支持 H2 (优化器/NCC pixel-locking),\n');
  fprintf('        需改 ncc_initial_center 亚像素 / LM refine.\n');
else
  fprintf('  结论: 介于两者之间, 模型失配为主但优化器也有残余偏置, 两手都要抓.\n');
end
fprintf('================================================================\n\n');

% ---------- 落盘 (output/probe, gitignored) ----------
outdir = fullfile(proj_root, 'output', 'probe');
if exist(outdir,'dir')~=7, mkdir(outdir); end
ts = datestr(now, 'yyyymmddTHHMMSS');
out = struct('rows', rows, 'mean_bias_sim', mean_sim, 'mean_bias_ic', mean_ic, ...
             'ratio_ic_over_sim', ratio, 'noise_DN', probe_opts.noise_DN, ...
             'timestamp', ts);
try
  save(fullfile(outdir, sprintf('probe_inverse_crime_%s.mat', ts)), 'out');
catch, end

end


% =====================================================================
function patch = local_make_ic_patch(spec, params, cfg)
% inverse-crime patch: 用 fit 的前向模型 (render_template_patch, aa=4 + conv2)
% 在真值中心渲染, 1-T 转亮度后走同一 add_background_and_noise 管线生成 DN.
% σ_PSF 用与 fit 完全相同的 clamp: max(compute_psf_sigma(z), min_sigma_psf_pix=0.5).
N = params.window_size_pix;
[~, psf_info] = compute_psf_sigma(params.z_defocus_mm, cfg);
sigma_psf_pix = max(psf_info.sigma_psf_pix, 0.5);   % 对齐 fit_template_center 默认下限
T = render_template_patch(spec, N, params.u_true_pix, params.v_true_pix, ...
                          sigma_psf_pix, cfg, struct('aa_factor', 4));
% T: 1=暗特征核心, 0=亮背景 ; 仿真器 I_downsampled: 1=亮, 0=暗 → 亮度 = 1 - T
I_bright = 1 - T;
I_DN = add_background_and_noise(I_bright, params, cfg);
patch = struct('I_DN', I_DN, 'u_true_pix', params.u_true_pix, ...
               'v_true_pix', params.v_true_pix, 'sigma_psf_pix', sigma_psf_pix);
end
