function result = fit_concentric_center(I_DN, u_init_pix, v_init_pix, ...
                                        R_um_arr, cfg, z_mm)
% fit_concentric_center  通用 7 环同心圆中心拟合 (A1/A2/A3/A4 共享主入口)
%
%   result = fit_concentric_center(I_DN, u_init, v_init, R_um_arr, cfg)
%   result = fit_concentric_center(I_DN, u_init, v_init, R_um_arr, cfg, z_mm)
%
% 由 fit_A2_center 抽象而来, R_um_arr 显式传入 (代替原硬编码的 cfg.A2_R_um),
% 算法/QC/Tier-2 兜底逻辑完全一致.
%
% 输入:
%   I_DN            uint16/double [N x N], 局部 12-bit 图
%   u_init_pix      中心初值 u (1-based 局部)
%   v_init_pix      中心初值 v
%   R_um_arr        [1 x 7] 7 个边缘半径 (μm), 单调递增
%   cfg             struct (cfg_default)
%   z_mm            (可选) 离焦量, 传入时启用 Tier-2 R-outer-only 兜底
%
% 输出 result struct (字段顺序与 fit_A2_center 完全一致):
%   .u_c_pix, .v_c_pix, .sigma_center_u_pix, .sigma_center_v_pix,
%   .scale_pix_per_um, .rms_fit_pix, .n_edge_points,
%   .n_rings_detected, .n_rings_paired_unresolved,
%   .qc_pass, .qc_reason, .diagnostics

    if nargin < 6, z_mm = NaN; end

    assert(numel(R_um_arr) == 7, ...
        'fit_concentric_center: v0.1 仅支持 7 边几何, got %d', numel(R_um_arr));

    result = struct();

    % Step 1: 边界 & 饱和 QC
    if ~isequal(size(I_DN, 1), size(I_DN, 2))
        result.qc_pass   = false;
        result.qc_reason = 'non_square_input';
        result = fill_default_fields(result);
        return;
    end
    N = size(I_DN, 1);

    if u_init_pix < cfg.qc_boundary_margin_pix || ...
       u_init_pix > N - cfg.qc_boundary_margin_pix || ...
       v_init_pix < cfg.qc_boundary_margin_pix || ...
       v_init_pix > N - cfg.qc_boundary_margin_pix
        result.qc_pass   = false;
        result.qc_reason = 'boundary_touch';
        result = fill_default_fields(result);
        return;
    end

    if max(I_DN(:)) >= cfg.qc_saturation_DN
        result.qc_pass   = false;
        result.qc_reason = 'saturation';
        result = fill_default_fields(result);
        return;
    end

    % Step 2: 背景平面拟合
    R_nominal_pix = R_um_arr * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    R7_pix        = R_nominal_pix(end);

    [U_grid, V_grid] = meshgrid(1:N, 1:N);
    r_init = sqrt((U_grid - u_init_pix).^2 + (V_grid - v_init_pix).^2);
    feature_mask = r_init < (R7_pix + cfg.feature_mask_margin_pix);

    I_DN_d = double(I_DN);
    [B_DN, bg_info] = fit_background_plane(I_DN_d, feature_mask, cfg);

    if bg_info.failed
        result.qc_pass   = false;
        result.qc_reason = sprintf('background_fit_failed:%s', ...
                                   bg_info.fail_reason_str);
        result.diagnostics = struct('bg_info', bg_info);
        result = fill_default_fields(result);
        return;
    end

    % Step 3: 正特征信号
    S = B_DN - I_DN_d;

    % Step 4: 边缘提取 (复用 extract_radial_edges, paired idx=[5,6] 在所有 A 类共享)
    % extract_radial_edges 内部使用 cfg.A2_R_um? 不, 它接受 R_nominal_pix 参数.
    edges = extract_radial_edges(S, u_init_pix, v_init_pix, R_nominal_pix, cfg);

    % Step 5: 环检出统计
    if isempty(edges)
        n_rings_detected = 0;
        edge_ids_unique  = [];
    else
        edge_ids_unique  = unique([edges.edge_idx]);
        n_rings_detected = numel(edge_ids_unique);
    end

    missing_in_paired = setdiff(cfg.fit_paired_indices, edge_ids_unique);
    n_paired_unresolved = numel(missing_in_paired);

    if n_rings_detected < cfg.fit_min_rings_required
        % Tier-2 兜底: outer-only fit (scale 固定)
        if isfield(cfg, 'fit_outer_only_enabled') && cfg.fit_outer_only_enabled ...
                && isfinite(z_mm)
            % 把 R_um_arr 注入 cfg 临时副本, 调用 fit_R7_only (A2 命名延续 v0.1.1)
            cfg_local = cfg;
            cfg_local.A2_R_um = R_um_arr;
            result_t2 = fit_R7_only(I_DN, u_init_pix, v_init_pix, cfg_local, z_mm);
            if result_t2.qc_pass
                result_t2.diagnostics.tier1_fail_reason = sprintf('too_few_rings:%d', ...
                                                                  n_rings_detected);
                result_t2.diagnostics.tier1_edges       = edges;
                result_t2.diagnostics.R_um_arr_used     = R_um_arr;
                result = result_t2;
                return;
            end
        end

        result.qc_pass                       = false;
        result.qc_reason                     = sprintf('too_few_rings:%d', ...
                                                       n_rings_detected);
        result.n_rings_detected              = n_rings_detected;
        result.n_rings_paired_unresolved     = n_paired_unresolved;
        result.diagnostics                   = struct('bg_info', bg_info, ...
                                                      'edges', edges);
        result = fill_default_fields(result);
        return;
    end

    % Step 6: lsqnonlin 主拟合
    x0 = [u_init_pix; v_init_pix; abs(cfg.M_dimless) / cfg.p_um_per_pix];

    u_e    = [edges.u_pix]';
    v_e    = [edges.v_pix]';
    R_m_um = R_um_arr([edges.edge_idx])';
    w_e    = [edges.weight]';

    residual_fn = @(x) sqrt(w_e) .* ( ...
        sqrt((u_e - x(1)).^2 + (v_e - x(2)).^2) - x(3) * R_m_um);

    opts = optimoptions('lsqnonlin', ...
        'Algorithm', 'levenberg-marquardt', ...
        'MaxIterations', cfg.fit_lsqnonlin_max_iter, ...
        'StepTolerance', cfg.fit_lsqnonlin_tol_x, ...
        'FunctionTolerance', cfg.fit_lsqnonlin_tol_fun, ...
        'Display', 'off');

    [x_fit, ~, residual, exitflag, ~, ~, J] = lsqnonlin(residual_fn, x0, [], [], opts);

    if exitflag <= 0
        result.qc_pass   = false;
        result.qc_reason = sprintf('lsqnonlin_fail:exitflag=%d', exitflag);
        result.n_rings_detected           = n_rings_detected;
        result.n_rings_paired_unresolved  = n_paired_unresolved;
        result.diagnostics = struct('bg_info', bg_info, ...
                                    'edges', edges, ...
                                    'exitflag', exitflag);
        result = fill_default_fields(result);
        return;
    end

    % Step 7: 3σ 残差剔除 + 重拟合
    sigma_r_mad = 1.4826 * median(abs(residual - median(residual)));
    if sigma_r_mad < eps('double')
        keep_mask = true(size(residual));
    else
        keep_mask = abs(residual) <= 3 * sigma_r_mad;
    end

    min_keep_for_refit = cfg.fit_min_rings_required * cfg.fit_edge_num_angles * 0.5;
    if sum(keep_mask) >= min_keep_for_refit && sum(keep_mask) < numel(residual)
        u_e_k    = u_e(keep_mask);
        v_e_k    = v_e(keep_mask);
        R_m_um_k = R_m_um(keep_mask);
        w_e_k    = w_e(keep_mask);

        residual_fn_k = @(x) sqrt(w_e_k) .* ( ...
            sqrt((u_e_k - x(1)).^2 + (v_e_k - x(2)).^2) - x(3) * R_m_um_k);

        x_fit_saved    = x_fit;
        residual_saved = residual;
        [x_fit, ~, residual, exitflag_2, ~, ~, J_2] = ...
            lsqnonlin(residual_fn_k, x_fit, [], [], opts);

        if exitflag_2 > 0
            J = J_2;
            exitflag = exitflag_2;   %#ok<NASGU>
        else
            x_fit    = x_fit_saved;
            residual = residual_saved;
        end
    end

    % Step 8: 协方差 (QR-based, 不用 inv)
    n_used = numel(residual);
    dof    = max(1, n_used - 3);
    sigma_r2 = sum(residual.^2) / dof;

    J_full = full(J);
    [~, R_mat] = qr(J_full, 0);

    if size(R_mat, 1) < 3 || rcond(R_mat) < cfg.fit_qr_rcond_min
        result.qc_pass   = false;
        result.qc_reason = 'jacobian_ill_conditioned';
        result.n_rings_detected          = n_rings_detected;
        result.n_rings_paired_unresolved = n_paired_unresolved;
        result.diagnostics = struct('bg_info', bg_info, ...
                                    'edges', edges, ...
                                    'rcond_R', rcond(R_mat));
        result = fill_default_fields(result);
        return;
    end

    Rinv_eye = R_mat \ eye(size(R_mat, 2));
    cov_x    = (Rinv_eye * Rinv_eye') * sigma_r2;

    sigma_uc_pix = sqrt(max(cov_x(1, 1), 0));
    sigma_vc_pix = sqrt(max(cov_x(2, 2), 0));

    % Step 9: 残差 RMS + 最终 QC
    rms_fit_pix = sqrt(mean(residual.^2));

    qc_pass   = true;
    qc_reason = 'ok';
    if rms_fit_pix > cfg.qc_rms_fit_max_pix
        qc_pass   = false;
        qc_reason = sprintf('rms_too_large:%.3f', rms_fit_pix);
    elseif sigma_uc_pix > cfg.qc_sigma_center_max_pix || ...
           sigma_vc_pix > cfg.qc_sigma_center_max_pix
        qc_pass   = false;
        qc_reason = sprintf('sigma_center_too_large:u=%.4f,v=%.4f', ...
                            sigma_uc_pix, sigma_vc_pix);
    end

    % Step 10: 输出
    result.u_c_pix                       = x_fit(1);
    result.v_c_pix                       = x_fit(2);
    result.sigma_center_u_pix            = sigma_uc_pix;
    result.sigma_center_v_pix            = sigma_vc_pix;
    result.scale_pix_per_um              = x_fit(3);
    result.rms_fit_pix                   = rms_fit_pix;
    result.n_edge_points                 = n_used;
    result.n_rings_detected              = n_rings_detected;
    result.n_rings_paired_unresolved     = n_paired_unresolved;
    result.qc_pass                       = qc_pass;
    result.qc_reason                     = qc_reason;
    result.diagnostics = struct( ...
        'bg_info',            bg_info, ...
        'edges',              edges, ...
        'exitflag',           exitflag, ...
        'n_keep_after_3sig',  sum(keep_mask), ...
        'sigma_r_mad',        sigma_r_mad, ...
        'R_um_arr_used',      R_um_arr);
end


function result = fill_default_fields(result)
    fields_default = struct( ...
        'u_c_pix',                   NaN, ...
        'v_c_pix',                   NaN, ...
        'sigma_center_u_pix',        NaN, ...
        'sigma_center_v_pix',        NaN, ...
        'scale_pix_per_um',          NaN, ...
        'rms_fit_pix',               NaN, ...
        'n_edge_points',             0,   ...
        'n_rings_detected',          0,   ...
        'n_rings_paired_unresolved', 0,   ...
        'diagnostics',               struct());

    fn = fieldnames(fields_default);
    for k = 1:numel(fn)
        if ~isfield(result, fn{k})
            result.(fn{k}) = fields_default.(fn{k});
        end
    end
end
