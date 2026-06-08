function result = fit_template_center(image_patch, feature_spec, ...
                                       u_init_pix, v_init_pix, z_mm, cfg, opts)
% fit_template_center  (Task 3) PSF-aware template forward model 中心拟合
%
% 用法:
%   res = fit_template_center(I_DN, spec, u0, v0, z_mm, cfg);
%   res = fit_template_center(I_DN, spec, u0, v0, z_mm, cfg, opts);
%
% 输入:
%   image_patch    [Ni_v × Ni_u] 观测图 (uint16/double); 内部转 double; 假定
%                  "亮背景 + 暗特征" 取向, 与 simulate_feature_patch 一致
%   feature_spec   struct, build_feature_spec 输出 (.type ∈ {concentric, crosshair})
%   u_init_pix     初值中心 u (image 坐标, 1-based 子像素)
%   v_init_pix     初值中心 v
%   z_mm           离焦量 (mm); PSF σ 由 compute_psf_sigma(z, cfg) 给出
%   cfg            项目 cfg
%   opts           (可选) struct:
%                    .use_ncc_init        true (默认): 用 ncc_initial_center 精化初值
%                    .search_radius_pix   NCC 搜索半径 (默认 type-aware)
%                    .window_radius_pix   fit 窗口半径 (默认 type-aware, 适配 feature 尺寸)
%                    .use_circular_mask   true (A 默认) / false (B 默认): 是否仅用窗内圆盘
%                    .max_iter            外层 LM 最大迭代 (默认 30)
%                    .tol_theta           中心步长收敛阈值 (默认 1e-4 pix)
%                    .tol_grad            J'*r 范数阈值 (默认 1e-6)
%                    .lambda0             LM 阻尼初值 (默认 1e-3)
%                    .min_sigma_psf_pix   PSF σ 下限 (默认 0.5 pix, 防 delta 渲染失稳)
%                    .solver              'auto' (默认) | 'lsqnonlin' | 'lm'
%                                         'auto' = 探测 lsqnonlin 是否存在
%                    .verbose             true → 打印 LM 进度 (默认 false)
%                    .cov_jacobian_mode   'analytic' (默认) | 'fd' | 'both'
%                                         协方差 Jacobian: 解析 (廉价) /
%                                         FD fallback / 两套交叉校验
%                    .cov_fd_step_pix     FD Jacobian 步长 (默认 0.5 pix)
%                    .cov_rcond_min       2×2 G 矩阵 rcond 阈值 (默认 1e-10)
%                                         低于则 low_observability=true
%
% 输出:
%   result  struct:
%     .success             logical, 优化是否成功收敛
%     .u_fit_pix           [scalar] 拟合中心 u (image 坐标, 1-based 子像素)
%     .v_fit_pix           同
%     .sigma_center_u_pix  (Task 4A) sqrt(Σ_θ(1,1)), 协方差派生 raw σ_fit
%                          (病态时 Inf); 字段名与 legacy fit_concentric_center 对齐
%     .sigma_center_v_pix  同
%     .sigma_used_u_pix    (Task 4B) max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)
%                          保守 sigma_used, 给 WLS / Task 4C primary 替换用
%     .sigma_used_v_pix    同
%     .covariance          (Task 4A) 完整诊断 (Σ_2×2 / σ̂_resid /
%                          low_observability / jacobian_mode / FD-vs-analytic
%                          rel_diff / ...), 见 template_center_covariance 文档
%     .uncertainty         (Task 4B) sigma_used 分量诊断 (u/v 各 4 分量 +
%                          dominant_str + lut 透传), 见 compute_sigma_used 文档
%     .alpha               [4×1] 线性参数 [b0; bu; bv; a]; a > 0 ↔ 暗特征振幅
%     .residual_norm       ||r|| 在最优点
%     .residual_rms_DN    sqrt(SSE / n)
%     .n_iter             外层 LM 迭代数
%     .exitflag           > 0 = 成功; <= 0 = 失败 (含未收敛)
%     .solver_used        'lsqnonlin' | 'lm'
%     .sigma_psf_pix      使用的 PSF σ (pix)
%     .z_mm               透传输入
%     .u_init_pix         透传输入 (调用者给的初值)
%     .v_init_pix         同
%     .u_init_used_pix    NCC 后实际进入 LM 的初值
%     .v_init_used_pix    同
%     .ncc_info           ncc_initial_center 的诊断
%     .window_radius_pix  使用的窗口半径
%     .n_pixels_used      参与 fit 的像素数
%     .template_size_pix  渲染模板时的 N_pix
%     .design_info_final  最后一次线性求解的 solve_linear_nuisance_qr 诊断
%     .feature_type       feature_spec.type
%     .feature_name       feature_spec.name (如有)
%
% 设计:
%   外层 LM / lsqnonlin 仅对 (u_c, v_c) 做非线性优化, 线性 nuisance
%   [b0, bu, bv, a] 在内层 QR 投影出 (variable projection). PSF 固定, 不参与
%   拟合 (docs/archive/HANDOFF §4.3).  禁 inv() (项目硬性规则).
%
%   按 feature_spec.type 在本函数顶部设置 type-aware 默认 (窗口半径, 圆盘 mask),
%   核心算法对两类 pattern 共享.  fit_template_center_A / _B 是薄壳 (类型校验
%   + 调本函数), 便于上层显式按类选择.

if nargin < 7 || isempty(opts), opts = struct(); end

% ============================================================
%  输入校验
% ============================================================
assert(isstruct(feature_spec) && isfield(feature_spec, 'type'), ...
    'fit_template_center: feature_spec must have .type');
assert(isscalar(u_init_pix) && isfinite(u_init_pix), ...
    'fit_template_center: u_init_pix must be finite scalar');
assert(isscalar(v_init_pix) && isfinite(v_init_pix), ...
    'fit_template_center: v_init_pix must be finite scalar');
assert(isscalar(z_mm) && isfinite(z_mm), ...
    'fit_template_center: z_mm must be finite scalar');

ftype = lower(char(feature_spec.type));

% ============================================================
%  Type-aware 默认参数
% ============================================================
opts = local_fill_defaults(opts, feature_spec, ftype, cfg);

% ============================================================
%  PSF σ (固定)
% ============================================================
[~, psf_info] = compute_psf_sigma(z_mm, cfg);
sigma_psf_pix = max(psf_info.sigma_psf_pix, opts.min_sigma_psf_pix);

% ============================================================
%  NCC 粗定位 (可选)
% ============================================================
[Ni_v, Ni_u] = size(image_patch);

u0_pre = u_init_pix;
v0_pre = v_init_pix;
ncc_info = struct('ok', false, 'fail_reason', 'skipped', ...
                  'ncc_peak', NaN, 'ncc_peak_ratio', NaN, ...
                  'integer_offset_u', 0, 'integer_offset_v', 0, ...
                  'subpixel_dx', 0, 'subpixel_dy', 0, ...
                  'search_radius_pix', opts.search_radius_pix);

if opts.use_ncc_init
    N_t_ncc = opts.ncc_template_size_pix;
    try
        T_init = render_template_patch(feature_spec, N_t_ncc, ...
            (N_t_ncc + 1) / 2, (N_t_ncc + 1) / 2, sigma_psf_pix, cfg);
        [u0_pre, v0_pre, ncc_info] = ncc_initial_center( ...
            image_patch, T_init, ...
            u_init_pix, v_init_pix, ...
            (N_t_ncc + 1) / 2, (N_t_ncc + 1) / 2, ...
            struct('search_radius_pix', opts.search_radius_pix));
    catch ME
        ncc_info.fail_reason = sprintf('ncc_threw:%s', ME.identifier);
    end
end

% ============================================================
%  构建拟合窗口
% ============================================================
R_win = opts.window_radius_pix;
u0_int = round(u0_pre);
v0_int = round(v0_pre);

u_lo = max(1,    u0_int - R_win);
u_hi = min(Ni_u, u0_int + R_win);
v_lo = max(1,    v0_int - R_win);
v_hi = min(Ni_v, v0_int + R_win);

% 确保窗口为正方形 (template 渲染需要), 取实际可用的较小半径
half_u = min(u0_int - u_lo, u_hi - u0_int);
half_v = min(v0_int - v_lo, v_hi - v0_int);
half = min(half_u, half_v);
half = max(half, opts.min_window_radius_pix);

u_lo = u0_int - half;
u_hi = u0_int + half;
v_lo = v0_int - half;
v_hi = v0_int + half;

% 再次裁到 image 边界 (若 init 过靠边)
u_lo = max(1, u_lo); u_hi = min(Ni_u, u_hi);
v_lo = max(1, v_lo); v_hi = min(Ni_v, v_hi);

% 现在窗口可能不是正方形; 取交集为正方形 (template 渲染要求 square N_pix)
side_u = u_hi - u_lo;
side_v = v_hi - v_lo;
side = min(side_u, side_v);
% center 在窗口内的相对位置可能略偏, 但 OK; 重新对齐让窗口 == (side+1)×(side+1)
u_hi = u_lo + side;
v_hi = v_lo + side;

N_win = side + 1;

[Ug, Vg] = meshgrid(u_lo:u_hi, v_lo:v_hi);
I_window = double(image_patch(v_lo:v_hi, u_lo:u_hi));

% 圆盘 mask (A 类默认 true, B 类默认 false)
if opts.use_circular_mask
    R_mask = min(half, R_win);
    in_mask = (Ug - u0_pre).^2 + (Vg - v0_pre).^2 <= R_mask^2;
else
    in_mask = true(size(Ug));
end

mask_lin_idx = find(in_mask);          % template / window 内的线性索引
u_pix_vec    = Ug(mask_lin_idx);
v_pix_vec    = Vg(mask_lin_idx);
I_vec        = I_window(mask_lin_idx);

n_pix_used = numel(I_vec);

% ============================================================
%  外层非线性优化 ctx
% ============================================================
ctx = struct( ...
    'feature_spec',  feature_spec, ...
    'sigma_psf_pix', sigma_psf_pix, ...
    'cfg',           cfg, ...
    'N_win',         N_win, ...
    'u_lo',          u_lo, ...
    'v_lo',          v_lo, ...
    'u_pix',         u_pix_vec, ...
    'v_pix',         v_pix_vec, ...
    'I_vec',         I_vec, ...
    'mask_lin_idx',  mask_lin_idx, ...
    'render_opts',   struct('aa_factor',         opts.template_aa_factor, ...
                            'psf_radius_factor',  opts.template_psf_radius_factor, ...
                            'normalize',          'peak'));

theta0 = [u0_pre; v0_pre];
resid_fn = @(theta) template_objective_center_only(theta, ctx);

% ============================================================
%  Solver 选择
% ============================================================
solver_used = local_pick_solver(opts.solver);

switch solver_used
    case 'lsqnonlin'
        [theta_hat, exitflag, n_iter] = local_run_lsqnonlin( ...
            resid_fn, theta0, opts);
    case 'lm'
        [theta_hat, exitflag, n_iter] = local_run_lm( ...
            resid_fn, theta0, opts);
    otherwise
        error('fit_template_center:bad_solver', ...
            'unknown solver = %s', solver_used);
end

% ============================================================
%  在最优点重算一次拿 alpha / T / 诊断
% ============================================================
[res_final, alpha_final, ~, design_info_final] = ...
    template_objective_center_only(theta_hat, ctx);

residual_norm = norm(res_final);
residual_rms_DN = sqrt(sum(res_final .^ 2) / max(1, n_pix_used));

% ============================================================
%  Task 4A: 2×2 中心协方差 (Schur complement + QR, 禁 inv)
% ============================================================
% 重新渲染一次最优 T_full (供解析 Jacobian); 与 template_objective_center_only
% 的内部 render 一致, 但这里需要 N_win×N_win 完整矩阵, 不能只拿 T_vec.
u_c_tpl_hat = theta_hat(1) - ctx.u_lo + 1;
v_c_tpl_hat = theta_hat(2) - ctx.v_lo + 1;
T_full_hat = render_template_patch(ctx.feature_spec, ctx.N_win, ...
                                    u_c_tpl_hat, v_c_tpl_hat, ...
                                    ctx.sigma_psf_pix, ctx.cfg, ctx.render_opts);

cov_opts = struct( ...
    'jacobian_mode', opts.cov_jacobian_mode, ...
    'fd_step_pix',   opts.cov_fd_step_pix, ...
    'rcond_min',     opts.cov_rcond_min);

try
    cov_result = template_center_covariance(theta_hat, alpha_final, T_full_hat, ...
                                             res_final, ctx, cov_opts);
catch ME_cov
    % 协方差计算异常 (例如解析 Jacobian 路径出错), 不该崩主 fit. 填 NaN stub.
    cov_result = struct( ...
        'sigma_center_u_pix',  NaN, ...
        'sigma_center_v_pix',  NaN, ...
        'Sigma_center_pix2',   NaN(2,2), ...
        'sigma_residual_DN',   residual_rms_DN, ...
        'dof',                 max(1, n_pix_used - 6), ...
        'n_pixels_used',       n_pix_used, ...
        'rcond_G',             NaN, ...
        'abs_obs_ratio',       NaN, ...
        'low_observability',   true, ...
        'jacobian_mode',       opts.cov_jacobian_mode, ...
        'gradT_u_norm',        NaN, ...
        'gradT_v_norm',        NaN, ...
        'jacobian_fd_vs_analytic', struct('u_rel_diff', NaN, 'v_rel_diff', NaN), ...
        'error_id',            ME_cov.identifier, ...
        'error_message',       ME_cov.message);
end

% ============================================================
%  Task 4B: sigma_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)
% ============================================================
% LUT (Task 4B 阶段 mode='stub' 返回 cfg 默认; Task 5 后切 mode='lut').
% 异常 try/catch 兜底, 任何分量缺失都用 NaN 输出.
% feature_spec.name 是 'A2'/'B3'/... 形式, 直接传入 LUT.
if isfield(feature_spec, 'name') && (ischar(feature_spec.name) || isstring(feature_spec.name))
    feat_name_lut = char(feature_spec.name);
else
    feat_name_lut = '';   % LUT 实现里允许空字符 (Task 4B 全部 pattern 同默认)
end
try
    lut_entry = lookup_template_uncertainty_lut(feat_name_lut, z_mm, cfg);
    [sigma_used_u_pix, sigma_used_v_pix, sigma_used_components] = ...
        compute_sigma_used(cov_result.sigma_center_u_pix, ...
                           cov_result.sigma_center_v_pix, ...
                           lut_entry, cfg);
catch ME_su
    lut_entry = struct('error_id', ME_su.identifier, ...
                       'error_message', ME_su.message);
    sigma_used_u_pix = NaN;
    sigma_used_v_pix = NaN;
    sigma_used_components = struct( ...
        'u', struct('kappa_sigma_fit', NaN, 'sigma_mc_floor', NaN, ...
                    'sigma_model', NaN, 'sigma_floor', NaN, 'dominant_str', 'error'), ...
        'v', struct('kappa_sigma_fit', NaN, 'sigma_mc_floor', NaN, ...
                    'sigma_model', NaN, 'sigma_floor', NaN, 'dominant_str', 'error'), ...
        'lut', lut_entry);
end

% ============================================================
%  打包输出
% ============================================================
if isfield(feature_spec, 'name') && (ischar(feature_spec.name) || isstring(feature_spec.name))
    feat_name = char(feature_spec.name);
else
    feat_name = '';
end

result = struct( ...
    'success',             exitflag > 0, ...
    'u_fit_pix',           theta_hat(1), ...
    'v_fit_pix',           theta_hat(2), ...
    'sigma_center_u_pix',  cov_result.sigma_center_u_pix, ...
    'sigma_center_v_pix',  cov_result.sigma_center_v_pix, ...
    'sigma_used_u_pix',    sigma_used_u_pix, ...
    'sigma_used_v_pix',    sigma_used_v_pix, ...
    'alpha',               alpha_final, ...
    'residual_norm',       residual_norm, ...
    'residual_rms_DN',     residual_rms_DN, ...
    'n_iter',              n_iter, ...
    'exitflag',            exitflag, ...
    'solver_used',         solver_used, ...
    'sigma_psf_pix',       sigma_psf_pix, ...
    'z_mm',                z_mm, ...
    'u_init_pix',          u_init_pix, ...
    'v_init_pix',          v_init_pix, ...
    'u_init_used_pix',     u0_pre, ...
    'v_init_used_pix',     v0_pre, ...
    'ncc_info',            ncc_info, ...
    'window_radius_pix',   half, ...
    'window_u_lo',         u_lo, ...
    'window_v_lo',         v_lo, ...
    'n_pixels_used',       n_pix_used, ...
    'template_size_pix',   N_win, ...
    'design_info_final',   design_info_final, ...
    'covariance',          cov_result, ...
    'uncertainty',         sigma_used_components, ...
    'feature_type',        ftype, ...
    'feature_name',        feat_name);

end


% ============================================================
%  Local helpers
% ============================================================

function opts = local_fill_defaults(opts, feature_spec, ftype, cfg)
% type-aware 默认.  保守值, 让 z 大时也有足够 context.

% 通用默认
if ~isfield(opts, 'use_ncc_init'),      opts.use_ncc_init      = true;  end
if ~isfield(opts, 'max_iter'),          opts.max_iter          = 30;    end
if ~isfield(opts, 'tol_theta'),         opts.tol_theta         = 1e-4;  end
if ~isfield(opts, 'tol_grad'),          opts.tol_grad          = 1e-6;  end
if ~isfield(opts, 'lambda0'),           opts.lambda0           = 1e-3;  end
if ~isfield(opts, 'min_sigma_psf_pix'), opts.min_sigma_psf_pix = 0.5;   end
if ~isfield(opts, 'solver'),            opts.solver            = 'auto'; end
if ~isfield(opts, 'verbose'),           opts.verbose           = false; end
if ~isfield(opts, 'min_window_radius_pix'), opts.min_window_radius_pix = 8; end
if ~isfield(opts, 'ncc_template_size_pix')
    opts.ncc_template_size_pix = cfg.sim_default_window_pix;  % 与 simulate patch 一致 (512)
end

% Task 4A: 协方差选项
if ~isfield(opts, 'cov_jacobian_mode'), opts.cov_jacobian_mode = 'analytic'; end
if ~isfield(opts, 'cov_fd_step_pix'),   opts.cov_fd_step_pix   = 0.5;        end
if ~isfield(opts, 'cov_rcond_min'),     opts.cov_rcond_min     = 1e-10;      end

% 模板渲染保真度 (pixel-locking 实验/调参; 默认 aa=4 与历史 bit-exact).
% 提高 aa_factor → 模板边缘抗锯齿更细 → 减小与仿真器(oversample=10)的渲染失配 → 减小
% 相位相关偶 bias(pixel-locking). 代价: 渲染变慢 (aa² 子采样).
if ~isfield(opts, 'template_aa_factor'),         opts.template_aa_factor = 4; end
if ~isfield(opts, 'template_psf_radius_factor'), opts.template_psf_radius_factor = 3; end

% type-aware
p = cfg.p_um_per_pix;
switch ftype
    case 'concentric'
        % R_outer 外圈半径 → 窗口 1.6 × R + 5 pix
        R_outer_um = max(feature_spec.R_um_arr);
        R_outer_pix = R_outer_um / p;
        if ~isfield(opts, 'window_radius_pix')
            opts.window_radius_pix = max(20, ceil(1.6 * R_outer_pix + 5));
        end
        if ~isfield(opts, 'search_radius_pix')
            opts.search_radius_pix = max(10, ceil(R_outer_pix * 0.5));
        end
        if ~isfield(opts, 'use_circular_mask')
            opts.use_circular_mask = true;
        end

    case 'crosshair'
        % 十字臂长 length / 2 + 余量
        L_um = feature_spec.length_um;
        lw_um = feature_spec.linewidth_um;
        L_pix = L_um / p;
        lw_pix = lw_um / p;
        if ~isfield(opts, 'window_radius_pix')
            opts.window_radius_pix = max(30, ceil(0.55 * L_pix + 3 * lw_pix + 5));
        end
        if ~isfield(opts, 'search_radius_pix')
            opts.search_radius_pix = max(10, ceil(L_pix * 0.15));
        end
        if ~isfield(opts, 'use_circular_mask')
            opts.use_circular_mask = false;     % B 类用方形 ROI
        end

    otherwise
        % 兜底
        if ~isfield(opts, 'window_radius_pix'), opts.window_radius_pix = 64;  end
        if ~isfield(opts, 'search_radius_pix'), opts.search_radius_pix = 20;  end
        if ~isfield(opts, 'use_circular_mask'), opts.use_circular_mask = false; end
end

end


function solver = local_pick_solver(requested)
switch lower(char(requested))
    case 'lsqnonlin'
        solver = 'lsqnonlin';
    case 'lm'
        solver = 'lm';
    case 'auto'
        if exist('lsqnonlin', 'file') == 2 || exist('lsqnonlin', 'builtin') == 5
            solver = 'lsqnonlin';
        else
            solver = 'lm';
        end
    otherwise
        error('fit_template_center:bad_solver_request', ...
            'unknown solver = %s', char(requested));
end
end


function [theta_hat, exitflag, n_iter] = local_run_lsqnonlin(resid_fn, theta0, opts)
% 包一层 lsqnonlin; 失败时退回内置 LM.
try
    if exist('optimoptions', 'file') == 2
        lsq_opts = optimoptions('lsqnonlin', ...
            'Algorithm',       'levenberg-marquardt', ...
            'MaxIterations',   opts.max_iter, ...
            'StepTolerance',   opts.tol_theta, ...
            'FunctionTolerance', 1e-8, ...
            'Display',         local_iif(opts.verbose, 'iter', 'off'));
    else
        % 老 MATLAB / 兜底: optimset
        lsq_opts = optimset('Algorithm', 'levenberg-marquardt', ...
            'MaxIter',       opts.max_iter, ...
            'TolX',          opts.tol_theta, ...
            'TolFun',        1e-8, ...
            'Display',       local_iif(opts.verbose, 'iter', 'off'));
    end
    [theta_hat, ~, ~, exitflag, output] = lsqnonlin(resid_fn, theta0, [], [], lsq_opts);
    if isstruct(output) && isfield(output, 'iterations')
        n_iter = output.iterations;
    else
        n_iter = NaN;
    end
catch ME
    warning('fit_template_center:lsqnonlin_failed', ...
        'lsqnonlin failed (%s), falling back to internal LM', ME.identifier);
    [theta_hat, exitflag, n_iter] = local_run_lm(resid_fn, theta0, opts);
end
end


function [theta, exitflag, n_iter] = local_run_lm(resid_fn, theta0, opts)
% 手写 Levenberg-Marquardt, 用于 Octave 或无 Optimization Toolbox 场景.
% 中心 FD Jacobian, 自适应阻尼.  禁 inv() — 走 backslash.
theta = theta0(:);
lambda = opts.lambda0;
max_iter = opts.max_iter;
tol_theta = opts.tol_theta;
tol_grad = opts.tol_grad;
verbose = opts.verbose;

r = resid_fn(theta);
sse = sum(r .^ 2);

exitflag = 0;
n_iter = 0;
ever_accepted = false;   % 是否至少接受过一步 (区分"收敛于极小后 stall" vs "从初值就迈不动")

h_fd = 1e-3;   % FD 步长 (pix)

for it = 1:max_iter
    n_iter = it;

    % 中心差分 Jacobian (n_pix × 2)
    n_r = numel(r);
    J = zeros(n_r, numel(theta));
    for k = 1:numel(theta)
        tp = theta; tp(k) = tp(k) + h_fd;
        tm = theta; tm(k) = tm(k) - h_fd;
        rp = resid_fn(tp);
        rm = resid_fn(tm);
        J(:, k) = (rp - rm) / (2 * h_fd);
    end

    JtJ = J' * J;
    Jtr = J' * r;

    if norm(Jtr) < tol_grad
        exitflag = 3;
        if verbose, fprintf('  LM converged: |J''r|=%.2e\n', norm(Jtr)); end
        return;
    end

    accepted = false;
    for inner = 1:10
        % LM 阻尼 (Marquardt: λ × diag(JtJ))
        D = diag(diag(JtJ));
        H = JtJ + lambda * D + 1e-12 * eye(size(JtJ));
        % 用 backslash; 禁 inv()
        delta = -(H \ Jtr);

        theta_try = theta + delta;
        r_try = resid_fn(theta_try);
        sse_try = sum(r_try .^ 2);

        if sse_try < sse
            theta = theta_try;
            r = r_try;
            sse = sse_try;
            lambda = max(lambda / 3, 1e-10);
            accepted = true;
            ever_accepted = true;
            break;
        else
            lambda = lambda * 5;
            if lambda > 1e10
                break;
            end
        end
    end

    if ~accepted
        % 无法再降: 若此前已接受过步 → 已收敛于(局部)极小, 视为成功(exitflag=1);
        % 若从初值一步都迈不动 → 真失败(exitflag=-1)。下游 σ/low-obs gate 仍把
        % 病态拟合拦掉, 故"stall 于好极小"应判成功, 否则会被误丢、回退 legacy。
        if ever_accepted
            exitflag = 1;
        else
            exitflag = -1;
        end
        if verbose, fprintf('  LM stalled (ever_accepted=%d): λ=%.2e\n', ever_accepted, lambda); end
        return;
    end

    if verbose
        fprintf('  LM it=%d sse=%.4e |Δθ|=%.2e λ=%.2e\n', ...
            it, sse, norm(delta), lambda);
    end

    if norm(delta) < tol_theta
        exitflag = 2;
        return;
    end
end

if exitflag == 0
    exitflag = 1;   % 达到 max_iter, 视为部分成功
end
end


function y = local_iif(cond, a, b)
if cond
    y = a;
else
    y = b;
end
end
