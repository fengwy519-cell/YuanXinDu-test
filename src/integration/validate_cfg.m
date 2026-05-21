function [ok, msg] = validate_cfg(cfg)
% validate_cfg  检查 cfg 完整性和取值合理性
%
% 用法:
%   [ok, msg] = validate_cfg(cfg);
%
% 输入:
%   cfg   struct, 来自 cfg_default 或用户自定义
%
% 输出:
%   ok    logical, true = 全部通过
%   msg   char,    错误描述 (若 ok=false)
%
% 行为:
%   字段缺失或不合理时立即 error('validate_cfg:invalid', ...);
%   error 由调用方 try/catch 捕获时也能返回结构化错误.
%
% 检查项:
%   (1) 字段存在性: PROJECT_BACKGROUND.md 第 6 章列出的每个字段都必须存在
%   (2) 类型与取值范围合理性
%   (3) 枚举类字符串字段必须在允许集合内

ok = false;
msg = '';

% -- (1) 必需字段清单 (按背景文档第 6 章顺序) --
required_fields = { ...
    % 光学
    'M_dimless', 'p_um_per_pix', 'NA_obj_dimless', 'NA_img_dimless', 'lambda_um', ...
    % 传感器几何
    'sensor_width_pix', 'sensor_height_pix', 'sensor_center_u_pix', 'sensor_center_v_pix', ...
    % A2 几何
    'A2_R_um', 'A2_n_edges', 'A2_edge_polarity_str', ...
    % z 扫描
    'z_nominal_mm', 'N_frame', 'N_round', 'N_frame_min', 'N_z_min', ...
    % 仿真
    'sim_oversample', 'sim_sub_pix_um', 'sim_default_window_pix', 'sim_default_bg_DN', ...
    'sim_default_sigma_noise_DN', 'sim_default_seed', ...
    'psf_airy_sigma_factor', 'psf_geom_disk_to_sigma_factor', ...
    % 拟合
    'fit_window_pix', 'fit_bg_order', 'fit_bg_residual_upgrade_DN', ...
    'fit_huber_c_factor', 'fit_huber_max_iter', 'fit_huber_tol', ...
    'fit_lsqnonlin_max_iter', 'fit_lsqnonlin_tol_x', 'fit_lsqnonlin_tol_fun', ...
    'fit_edge_num_angles', 'fit_edge_search_half_width_pix', ...
    'fit_edge_parabola_half_width_pix', 'fit_min_rings_required', 'fit_min_bg_points', ...
    'fit_edge_radial_step_pix', 'fit_edge_min_grad_DN', ...
    'fit_paired_indices', 'fit_paired_min_gap_pix', 'fit_paired_max_gap_pix', ...
    'fit_paired_weight_factor', ...
    % background mask
    'feature_mask_margin_pix', ...
    % QC
    'qc_boundary_margin_pix', 'qc_saturation_DN', 'qc_rms_fit_max_pix', ...
    'qc_sigma_center_max_pix', ...
    % 集成层
    'three_sigma_trim_factor', 'autocorr_min_N', 'autocorr_rho_gate', ...
    'sigma_center_mean_gate_pix', 'sigma_mean_combine_str', 'sigma_floor_pix', ...
    'rms_resid_gate_pix', 'max_resid_gate_pix', ...
    'fit_qr_rcond_min', 'chi2_red_warning_threshold', ...
    % 不确定度
    'theta_zero_floor_mrad', 'u_stage_residual_x_mrad', 'u_stage_residual_y_mrad', ...
    'stage_runout_mode_str', ...
    % 产品规范
    'theta_spec_mrad', 'U_raw_target_k2_mrad', ...
    % 输出路径
    'output_dir_base', 'test_output_dir_base', ...
    % 通用
    'run_seed' ...
    };

for kk = 1:numel(required_fields)
    fname = required_fields{kk};
    if ~isfield(cfg, fname)
        msg = sprintf('missing field: cfg.%s', fname);
        error('validate_cfg:invalid', '%s', msg);
    end
end

% -- (2) 类型与范围 --

% M_dimless ∈ {-1, +1}
if ~(isnumeric(cfg.M_dimless) && isscalar(cfg.M_dimless) && ...
        (cfg.M_dimless == -1 || cfg.M_dimless == 1))
    msg = sprintf('cfg.M_dimless must be -1 or +1, got %g', cfg.M_dimless);
    error('validate_cfg:invalid', '%s', msg);
end

% p_um_per_pix > 0
if ~(isnumeric(cfg.p_um_per_pix) && isscalar(cfg.p_um_per_pix) && cfg.p_um_per_pix > 0)
    msg = 'cfg.p_um_per_pix must be positive scalar';
    error('validate_cfg:invalid', '%s', msg);
end

% NA ∈ (0, 1)
for nm = {'NA_obj_dimless', 'NA_img_dimless'}
    v = cfg.(nm{1});
    if ~(isnumeric(v) && isscalar(v) && v > 0 && v < 1)
        msg = sprintf('cfg.%s must be in (0, 1)', nm{1});
        error('validate_cfg:invalid', '%s', msg);
    end
end

% lambda > 0
if ~(cfg.lambda_um > 0)
    msg = 'cfg.lambda_um must be positive';
    error('validate_cfg:invalid', '%s', msg);
end

% A2_R_um 单调递增
if ~(isnumeric(cfg.A2_R_um) && numel(cfg.A2_R_um) == cfg.A2_n_edges)
    msg = sprintf('cfg.A2_R_um must be numeric vector of length %d', cfg.A2_n_edges);
    error('validate_cfg:invalid', '%s', msg);
end
if any(diff(cfg.A2_R_um) <= 0)
    msg = 'cfg.A2_R_um must be strictly increasing';
    error('validate_cfg:invalid', '%s', msg);
end

% A2_edge_polarity_str 长度
if ~(iscell(cfg.A2_edge_polarity_str) && numel(cfg.A2_edge_polarity_str) == cfg.A2_n_edges)
    msg = 'cfg.A2_edge_polarity_str length must match A2_n_edges';
    error('validate_cfg:invalid', '%s', msg);
end

% z_nominal_mm 单调递增, 含 0
if ~isnumeric(cfg.z_nominal_mm) || numel(cfg.z_nominal_mm) < 2
    msg = 'cfg.z_nominal_mm must be numeric vector with length >= 2';
    error('validate_cfg:invalid', '%s', msg);
end
if any(diff(cfg.z_nominal_mm) <= 0)
    msg = 'cfg.z_nominal_mm must be strictly increasing';
    error('validate_cfg:invalid', '%s', msg);
end
if ~any(abs(cfg.z_nominal_mm) < eps)
    msg = 'cfg.z_nominal_mm must contain 0';
    error('validate_cfg:invalid', '%s', msg);
end

% 各计数字段必须为正整数
positive_int_fields = {'N_frame', 'N_round', 'N_frame_min', 'N_z_min', ...
    'sim_oversample', 'sim_default_window_pix', 'fit_window_pix', ...
    'fit_huber_max_iter', 'fit_lsqnonlin_max_iter', 'fit_edge_num_angles', ...
    'fit_min_rings_required', 'fit_min_bg_points', ...
    'sensor_width_pix', 'sensor_height_pix', 'A2_n_edges', ...
    'autocorr_min_N'};
for kk = 1:numel(positive_int_fields)
    nm = positive_int_fields{kk};
    v = cfg.(nm);
    if ~(isnumeric(v) && isscalar(v) && v > 0 && abs(v - round(v)) < eps)
        msg = sprintf('cfg.%s must be positive integer, got %g', nm, v);
        error('validate_cfg:invalid', '%s', msg);
    end
end

% 各 *_pix / *_DN / *_um / *_mrad 非负字段
nonneg_fields = {'p_um_per_pix', 'sensor_center_u_pix', 'sensor_center_v_pix', ...
    'sim_sub_pix_um', 'sim_default_bg_DN', 'sim_default_sigma_noise_DN', ...
    'psf_airy_sigma_factor', 'psf_geom_disk_to_sigma_factor', ...
    'fit_bg_residual_upgrade_DN', 'fit_huber_c_factor', 'fit_huber_tol', ...
    'fit_lsqnonlin_tol_x', 'fit_lsqnonlin_tol_fun', ...
    'fit_edge_search_half_width_pix', 'fit_edge_parabola_half_width_pix', ...
    'fit_edge_radial_step_pix', 'fit_edge_min_grad_DN', ...
    'fit_paired_min_gap_pix', 'fit_paired_max_gap_pix', 'fit_paired_weight_factor', ...
    'feature_mask_margin_pix', ...
    'qc_boundary_margin_pix', 'qc_saturation_DN', ...
    'qc_rms_fit_max_pix', 'qc_sigma_center_max_pix', ...
    'three_sigma_trim_factor', 'autocorr_rho_gate', ...
    'sigma_center_mean_gate_pix', 'sigma_floor_pix', ...
    'rms_resid_gate_pix', 'max_resid_gate_pix', ...
    'fit_qr_rcond_min', 'chi2_red_warning_threshold', ...
    'theta_zero_floor_mrad', 'u_stage_residual_x_mrad', 'u_stage_residual_y_mrad', ...
    'theta_spec_mrad', 'U_raw_target_k2_mrad', ...
    'lambda_um'};
for kk = 1:numel(nonneg_fields)
    nm = nonneg_fields{kk};
    v = cfg.(nm);
    if ~(isnumeric(v) && isscalar(v) && v >= 0)
        msg = sprintf('cfg.%s must be non-negative scalar, got %g', nm, v);
        error('validate_cfg:invalid', '%s', msg);
    end
end

% fit_bg_order 非负整数
if ~(isnumeric(cfg.fit_bg_order) && isscalar(cfg.fit_bg_order) && ...
        cfg.fit_bg_order >= 0 && abs(cfg.fit_bg_order - round(cfg.fit_bg_order)) < eps)
    msg = 'cfg.fit_bg_order must be non-negative integer';
    error('validate_cfg:invalid', '%s', msg);
end

% fit_paired_indices 两个递增正整数
if ~(isnumeric(cfg.fit_paired_indices) && numel(cfg.fit_paired_indices) == 2 && ...
        all(cfg.fit_paired_indices > 0) && cfg.fit_paired_indices(2) > cfg.fit_paired_indices(1))
    msg = 'cfg.fit_paired_indices must be 2 increasing positive integers';
    error('validate_cfg:invalid', '%s', msg);
end

% fit_paired_max_gap > fit_paired_min_gap
if cfg.fit_paired_max_gap_pix <= cfg.fit_paired_min_gap_pix
    msg = 'cfg.fit_paired_max_gap_pix must be > cfg.fit_paired_min_gap_pix';
    error('validate_cfg:invalid', '%s', msg);
end

% paired_weight_factor ∈ (0, 1]
if ~(cfg.fit_paired_weight_factor > 0 && cfg.fit_paired_weight_factor <= 1)
    msg = 'cfg.fit_paired_weight_factor must be in (0, 1]';
    error('validate_cfg:invalid', '%s', msg);
end

% (3) 枚举字符串字段
allowed_sigma_modes = {'max', 'rss', 'repeat_only', 'fit_only'};
if ~(ischar(cfg.sigma_mean_combine_str) && ...
        any(strcmp(cfg.sigma_mean_combine_str, allowed_sigma_modes)))
    msg = sprintf('cfg.sigma_mean_combine_str=%s not in {max,rss,repeat_only,fit_only}', ...
        cfg.sigma_mean_combine_str);
    error('validate_cfg:invalid', '%s', msg);
end

allowed_runout_modes = {'included_in_apparent'};
if ~(ischar(cfg.stage_runout_mode_str) && ...
        any(strcmp(cfg.stage_runout_mode_str, allowed_runout_modes)))
    msg = sprintf('cfg.stage_runout_mode_str=%s not in {included_in_apparent}', ...
        cfg.stage_runout_mode_str);
    error('validate_cfg:invalid', '%s', msg);
end

% 种子必须是 uint32 标量
for sname = {'sim_default_seed', 'run_seed'}
    v = cfg.(sname{1});
    if ~(isscalar(v) && isa(v, 'uint32'))
        msg = sprintf('cfg.%s must be uint32 scalar', sname{1});
        error('validate_cfg:invalid', '%s', msg);
    end
end

% 输出路径字符串非空
for pname = {'output_dir_base', 'test_output_dir_base'}
    v = cfg.(pname{1});
    if ~(ischar(v) && ~isempty(v))
        msg = sprintf('cfg.%s must be non-empty char', pname{1});
        error('validate_cfg:invalid', '%s', msg);
    end
end

% --- 全部通过 ---
ok = true;
msg = 'ok';

end
