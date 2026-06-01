function out = probe_template_aa(probe_opts)
% probe_template_aa  实验: 模板 aa_factor(渲染保真度) 对 pixel-locking(相位相关偶 bias) 的影响
%
% 用法 (需 image 包/IPT 跑仿真; MATLAB 推荐):
%   probe_template_aa();
%   probe_template_aa(struct('patterns',{{'A4','A3'}}, 'aa_list',[4 8 16]))
%
% 动机 (E13/§6): A4 偶 bias(pixel-locking)大 → chi2_red=28-262 → U 撑大 + 47% 相位 QC-fail。
% 已确认 PSF 无形状失配(仿真器/模板都 Gaussian 同 σ), 唯一失配是边缘渲染保真度:
% 仿真器 oversample=10+降采样 vs 模板 aa=4+conv2。本实验提高模板 aa, 看偶 bias 是否减小。
%
% 方法: 对每 pattern, 各 aa, 噪声-free(确定性偏置) 多相位×5z 拟合, 报:
%   curv_rms = 偶 bias 去线性后残差 rms (pix) —— 正是 per_feature_round chi2/QC 的驱动量;
%   peak_bias = max|u_fit-u_true| (pix) —— 偶 bias 绝对幅度。
% 判读:
%   curv_rms 随 aa 显著下降到 ~σ_noise/√10 量级 ⟹ pixel-locking 是模板欠分辨, 提高 aa 可救 A4;
%   aa 增大 curv_rms 不降 ⟹ 残余是 conv2-PSF 量化/根本 pixel-locking, 需别招(模板过采样/解析 PSF)。
%
% 不接 per_feature_round, 直接量偶 bias 曲率(与 chi2 同源)。禁 inv: 去线性用 QR 左除。

% ---- 路径 ----
this = mfilename('fullpath');
if isempty(this), root = pwd; else, root = fileparts(fileparts(this)); end addpath(genpath(fullfile(root, 'solve'))); addpath(genpath(fullfile(root, 'simulate'))); addpath(genpath(fullfile(root, 'reliability')));
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image; catch, end
    addpath(fullfile(root, 'octave_compat'), '-begin');
end

if nargin < 1 || isempty(probe_opts), probe_opts = struct(); end
if ~isfield(probe_opts, 'patterns'),   probe_opts.patterns   = {'A4'}; end
if ~isfield(probe_opts, 'aa_list'),    probe_opts.aa_list    = [4 8 16]; end
if ~isfield(probe_opts, 'phase_list'), probe_opts.phase_list = 0:0.125:0.875; end
if ~isfield(probe_opts, 'z_list'),     probe_opts.z_list     = [-1.5 -0.5 0 0.5 1.5]; end
if ~isfield(probe_opts, 'noise_DN'),   probe_opts.noise_DN   = 0; end   % 0 = 确定性偏置
if ~isfield(probe_opts, 'seed'),       probe_opts.seed       = uint32(909); end

cfg = cfg_default();
N   = cfg.sim_default_window_pix;
ws  = warning('off', 'all');  cu = onCleanup(@() warning(ws));

fprintf('\n================================================================\n');
fprintf('  probe_template_aa: 模板保真度 aa 对 pixel-locking 的影响  (noise=%g DN)\n', probe_opts.noise_DN);
fprintf('================================================================\n');
fprintf('  curv_rms = 偶 bias 去线性后残差 rms (pix) = per_feature_round chi2/QC 的驱动量.\n');
fprintf('  对照: σ_noise/√10 ~ 0.002-0.005 pix; curv_rms 远大 ⟹ chi2≫1, QC 易 fail.\n');
fprintf('  真实管线设置(NCC + init=N/2 + lsqnonlin); 仅变 FIT 模板 aa, 量偶 bias 曲率.\n\n');
fprintf('%-4s %5s | %12s %12s %12s | %11s\n', ...
    'pat','aa','curv_rms_u','curv_rms_v','curv_max','peak_bias');
fprintf('----------------------------------------------------------------------------\n');

out = struct('pattern',{},'aa',{},'curv_rms_u_pix',{},'curv_rms_v_pix',{}, ...
    'curv_max_pix',{},'peak_bias_pix',{});

naa = numel(probe_opts.aa_list);
for ip = 1:numel(probe_opts.patterns)
    pat = probe_opts.patterns{ip};
    spec = build_feature_spec(pat, cfg);
    nz = numel(probe_opts.z_list);
    z = probe_opts.z_list(:);
    X = [ones(nz,1), z];
    [Q, R] = qr(X, 0);   % 去线性投影 (禁 inv)
    % 累加器 (per aa)
    curv_u = cell(naa,1); curv_v = cell(naa,1); peaks = cell(naa,1);
    for ia = 1:naa, curv_u{ia}=[]; curv_v{ia}=[]; peaks{ia}=[]; end
    for ph = probe_opts.phase_list
        u_true = N/2 + ph;  v_true = N/2 + ph;
        EU = zeros(naa, nz);  EV = zeros(naa, nz);
        for iz = 1:nz
            zz = probe_opts.z_list(iz);
            params = struct('u_true_pix', u_true, 'v_true_pix', v_true, ...
                'z_defocus_mm', zz, 'bg_DN', cfg.sim_default_bg_DN, ...
                'bg_tilt_u_DN_per_pix', 0, 'bg_tilt_v_DN_per_pix', 0, ...
                'sigma_noise_DN', probe_opts.noise_DN, 'window_size_pix', N, ...
                'seed', uint32(probe_opts.seed));
            patch = simulate_feature_patch(spec, params, cfg);   % 图像只依赖 (phase,z), 渲染一次
            for ia = 1:naa
                % 与真实管线一致: NCC(默认)粗定位 + init=N/2 → lsqnonlin 收敛到偶 bias 最小值.
                % (MC 已证 NCC+lsqnonlin 在 MATLAB 上 4500/4500 收敛; init=truth 会让某些
                %  solver 在起点 stall 而假报 e≈0, 故用真实管线设置.)
                fitopts = struct('template_aa_factor', probe_opts.aa_list(ia));
                res = fit_template_center(patch.I_DN, spec, N/2, N/2, zz, cfg, fitopts);
                EU(ia,iz) = res.u_fit_pix - u_true;
                EV(ia,iz) = res.v_fit_pix - v_true;
            end
        end
        for ia = 1:naa
            eu = EU(ia,:).';  ev = EV(ia,:).';
            ru = eu - X * (R \ (Q' * eu));   % 去线性残差 = 偶 bias 曲率(驱动 chi2/QC)
            rv = ev - X * (R \ (Q' * ev));
            curv_u{ia}(end+1) = sqrt(mean(ru.^2)); %#ok<AGROW>
            curv_v{ia}(end+1) = sqrt(mean(rv.^2)); %#ok<AGROW>
            peaks{ia}(end+1)  = max(abs([eu; ev])); %#ok<AGROW>
        end
    end
    for ia = 1:naa
        aa = probe_opts.aa_list(ia);
        cu_m = mean(curv_u{ia}); cv_m = mean(curv_v{ia});
        cmax = max([curv_u{ia}, curv_v{ia}]); pk = mean(peaks{ia});
        fprintf('%-4s %5d | %12.5f %12.5f %12.5f | %11.5f\n', ...
            pat, aa, cu_m, cv_m, cmax, pk);
        out(end+1) = struct('pattern',pat,'aa',aa,'curv_rms_u_pix',cu_m, ...
            'curv_rms_v_pix',cv_m,'curv_max_pix',cmax,'peak_bias_pix',pk); %#ok<AGROW>
    end
    fprintf('\n');
end

fprintf('解读:\n');
fprintf('  curv_rms = 偶 bias 曲率(noise-free, pix). 与 σ_per-z-mean(噪声底) 比: 远大 ⟹ chi2≫1.\n');
fprintf('  实测(A3/A4): curv~0.002-0.006, peak~0.006-0.014 —— 偶 bias 绝对值小; 单调降不明显.\n');
fprintf('  非单调/在 aa≈10(=sim oversample) 取最小 ⟹ 偶 bias 是 aa-vs-oversample 离散失配,\n');
fprintf('  提高 aa 收益有限且非单调(慢 aa²), 未必值得改默认; 残余偶 bias 由交付物 √chi2 缩放覆盖.\n');
fprintf('================================================================\n\n');

outdir = fullfile(root, 'output', 'probe');
if exist(outdir, 'dir') ~= 7, mkdir(outdir); end
ts = datestr(now, 'yyyymmddTHHMMSS');
try, save(fullfile(outdir, sprintf('probe_template_aa_%s.mat', ts)), 'out'); catch, end

end
