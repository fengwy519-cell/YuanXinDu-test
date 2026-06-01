function record = run_single_mc_fit(job, cfg)
% run_single_mc_fit  (Task 5A) 单次 MC fit (parfor-safe)
%
% 用法:
%   record = run_single_mc_fit(job, cfg);
%
% 输入:
%   job   build_mc_jobs 返回的单元素 struct
%         (.pattern, .z_mm, .sigma_noise_DN, .phase_u_pix, .phase_v_pix, .seed)
%   cfg   项目 cfg (cfg_default 或 cfg + 自定义)
%
% 输出 record  struct (字段固定, 无论 success/error 都返回相同字段集合):
%   --- 输入透传 (用于按 cell 分组) ---
%   .job_idx              uint32
%   .pattern              char
%   .z_mm                 double
%   .sigma_noise_DN       double
%   .phase_u_pix          double
%   .phase_v_pix          double
%   .seed                 uint32
%   --- truth / fit 中心 ---
%   .u_true_pix           double, simulate_feature_patch 实际写入的 u_true
%   .v_true_pix           double
%   .u_fit_pix            double, fit_template_center 输出 (NaN on error)
%   .v_fit_pix            double
%   .e_u_pix              double, u_fit - u_true
%   .e_v_pix              double
%   --- 不确定度分量 ---
%   .sigma_fit_u_pix      double, raw Hessian-derived σ
%   .sigma_fit_v_pix      double
%   .sigma_used_u_pix     double, max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)
%   .sigma_used_v_pix     double
%   .kappa_u              double, 来自 LUT (Task 5 前都是 cfg 默认)
%   .kappa_v              double
%   .sigma_mc_floor_u_pix double, 同
%   .sigma_mc_floor_v_pix double
%   .sigma_model_u_pix    double, 同
%   .sigma_model_v_pix    double
%   --- 诊断 ---
%   .success              logical
%   .low_observability    logical (来自 covariance.low_observability)
%   .residual_rms_DN      double
%   .n_iter               double
%   .exitflag             double
%   .sigma_psf_pix        double, fit 使用的 PSF σ
%   .elapsed_s            double, simulate+fit 总耗时
%   --- 异常 ---
%   .error_id             char, '' 表示无异常
%   .error_msg            char
%
% 设计:
%   - parfor-safe: 不读写任何 persistent / 全局变量, 不依赖外部 rng 状态
%     (rng 由 simulate_feature_patch 内部根据 params.seed 重置).
%   - 出错路径(simulate / fit 任一抛错)依然返回完整字段, 字段值填 NaN/false,
%     error_id/error_msg 记录原因. 这样下游 struct concat 不会因字段集不一致崩.
%   - 不在这里做 LUT 落盘或 coverage 统计; 那是 Task 5B/5C.

t0 = tic;
record = make_mc_record_template(job);

try
    % --- 仿真窗口 / truth ---
    N = cfg.sim_default_window_pix;
    u_true = N/2 + job.phase_u_pix;
    v_true = N/2 + job.phase_v_pix;

    spec = build_feature_spec(job.pattern, cfg);

    % Task 6 σ_model 探针: Z 定位误差 (仿真用 actual = commanded+z_err, 拟合/分析仍用
    % commanded job.z_mm). 默认无 z_err_mm → z_sim=job.z_mm → bit-exact.
    z_sim = job.z_mm;
    if isfield(job, 'z_err_mm') && ~isempty(job.z_err_mm)
        z_sim = job.z_mm + double(job.z_err_mm);
    end

    params = struct( ...
        'u_true_pix',           u_true, ...
        'v_true_pix',           v_true, ...
        'z_defocus_mm',         z_sim, ...
        'bg_DN',                cfg.sim_default_bg_DN, ...
        'bg_tilt_u_DN_per_pix', 0, ...
        'bg_tilt_v_DN_per_pix', 0, ...
        'sigma_noise_DN',       job.sigma_noise_DN, ...
        'window_size_pix',      N, ...
        'seed',                 uint32(job.seed));

    % Task 6 σ_model 探针: stress 扰动注入仿真 (拟合不知情). 默认无 stress → bit-exact.
    if isfield(job, 'stress') && ~isempty(job.stress)
        params.stress = job.stress;
    end

    patch = simulate_feature_patch(spec, params, cfg);

    % --- fit (初值给几何中心, 模拟 NCC 之前的真实场景) ---
    % Task 5E: 取消原 |z|>=1 的 max_iter=12 节流. 探针 1 (诊断 §2.3) 证实该节流
    % 在大离焦下导致欠收敛 → 假性"随 |z| 增长"的中心偏置 (曾被误判为模型失配).
    % 充分收敛 (默认 max_iter=30) 后该偏置基本消失. 代价是大 |z| fit 更慢, 但
    % nominal 标定的正确性优先 (重负载在 MATLAB+parfor 跑).
    fit_opts = struct();
    res = fit_template_center(patch.I_DN, spec, N/2, N/2, job.z_mm, cfg, fit_opts);

    % --- 装填 record (按字段) ---
    record.u_true_pix = patch.u_true_pix;
    record.v_true_pix = patch.v_true_pix;
    record.u_fit_pix  = res.u_fit_pix;
    record.v_fit_pix  = res.v_fit_pix;
    record.e_u_pix    = res.u_fit_pix - patch.u_true_pix;
    record.e_v_pix    = res.v_fit_pix - patch.v_true_pix;

    record.sigma_fit_u_pix  = res.sigma_center_u_pix;
    record.sigma_fit_v_pix  = res.sigma_center_v_pix;
    record.sigma_used_u_pix = res.sigma_used_u_pix;
    record.sigma_used_v_pix = res.sigma_used_v_pix;

    if isstruct(res.uncertainty) && isstruct(res.uncertainty.lut)
        lut = res.uncertainty.lut;
        record.kappa_u              = get_or_nan(lut, 'kappa_u');
        record.kappa_v              = get_or_nan(lut, 'kappa_v');
        record.sigma_mc_floor_u_pix = get_or_nan(lut, 'sigma_mc_floor_u_pix');
        record.sigma_mc_floor_v_pix = get_or_nan(lut, 'sigma_mc_floor_v_pix');
        record.sigma_model_u_pix    = get_or_nan(lut, 'sigma_model_u_pix');
        record.sigma_model_v_pix    = get_or_nan(lut, 'sigma_model_v_pix');
    end

    record.success            = logical(res.success);
    if isstruct(res.covariance) && isfield(res.covariance, 'low_observability')
        record.low_observability = logical(res.covariance.low_observability);
    end
    record.residual_rms_DN    = res.residual_rms_DN;
    record.n_iter             = double(res.n_iter);
    record.exitflag           = double(res.exitflag);
    record.sigma_psf_pix      = res.sigma_psf_pix;

catch ME
    record.error_id  = char(ME.identifier);
    record.error_msg = char(ME.message);
end

record.elapsed_s = toc(t0);

end


% =========================================================================
function v = get_or_nan(s, fname)
if isfield(s, fname) && isnumeric(s.(fname)) && isscalar(s.(fname))
    v = double(s.(fname));
else
    v = NaN;
end
end
