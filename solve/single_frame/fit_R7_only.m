function result = fit_R7_only(I_DN, u_init_pix, v_init_pix, cfg, z_mm)
% fit_R7_only  Tier-2 兜底拟合: 只用 R7 边缘点, scale 固定为标定值, 拟合 (u_c, v_c).
%
%   result = fit_R7_only(I_DN, u_init_pix, v_init_pix, cfg, z_mm)
%
% 触发场景: Tier-1 (fit_A2_center 7 环路径) 因 too_few_rings 失败,
%           且调用方知道当前 z (实测时为对焦读数).
%
% 算法:
%   1) 由 z 经 compute_psf_sigma 得 σ_PSF;
%   2) 用 σ_PSF 自适应增大 feature_mask margin, 重新做背景平面拟合 (避免 PSF 尾翼污染);
%   3) extract_R7_edges_relaxed 提取 R7 边缘点 (阈值/搜索窗按 σ_PSF 缩放);
%   4) lsqnonlin 2 参数拟合 (u_c, v_c), R7_fixed_pix = A2_R_um(7) × |M|/p (标定 scale);
%   5) 3σ MAD 残差剔除后重拟合一次;
%   6) QR-based 协方差; QC 用 Tier-2 放宽阈值;
%   7) 输出 schema 与 fit_A2_center 一致, qc_reason = 'ok_degraded_R7_only' 标识退化.
%
% scale 固定 → 自由度从 N-3 提升到 N-2, 减小 σ_center.
% 输出 result struct 字段顺序/类型与 fit_A2_center 完全兼容.

    result = struct();

    if nargin < 5 || isempty(z_mm) || ~isfinite(z_mm)
        result.qc_pass   = false;
        result.qc_reason = 'tier2_no_z_provided';
        result = fill_default_fields(result);
        return;
    end

    % ---- 1. PSF σ from z ----
    [~, psf_info]       = compute_psf_sigma(z_mm, cfg);
    [~, psf_info_focus] = compute_psf_sigma(0,    cfg);
    sigma_psf_pix      = psf_info.sigma_psf_pix;
    sigma_in_focus_pix = psf_info_focus.sigma_psf_pix;

    % ---- 2. 几何 ----
    if ~isequal(size(I_DN, 1), size(I_DN, 2))
        result.qc_pass   = false;
        result.qc_reason = 'tier2_non_square_input';
        result = fill_default_fields(result);
        return;
    end
    N = size(I_DN, 1);

    R_nominal_pix = cfg.A2_R_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    R7_pix        = R_nominal_pix(end);

    % ---- 3. 背景重拟合 (PSF-aware margin) ----
    margin_eff = cfg.feature_mask_margin_pix + 2 * sigma_psf_pix;
    [U_grid, V_grid] = meshgrid(1:N, 1:N);
    r_init = sqrt((U_grid - u_init_pix).^2 + (V_grid - v_init_pix).^2);
    feature_mask = r_init < (R7_pix + margin_eff);

    I_DN_d = double(I_DN);
    [B_DN, bg_info] = fit_background_plane(I_DN_d, feature_mask, cfg);

    if bg_info.failed
        result.qc_pass   = false;
        result.qc_reason = sprintf('tier2_bg_fit_failed:%s', bg_info.fail_reason_str);
        result.diagnostics = struct('bg_info', bg_info, ...
                                    'sigma_psf_pix', sigma_psf_pix);
        result = fill_default_fields(result);
        return;
    end

    S = B_DN - I_DN_d;

    % ---- 4. R7-only 边缘提取 ----
    edges = extract_R7_edges_relaxed(S, u_init_pix, v_init_pix, ...
                                     R7_pix, sigma_psf_pix, sigma_in_focus_pix, cfg);

    n_r7 = numel(edges);
    if n_r7 < cfg.fit_outer_only_min_n_pts
        result.qc_pass   = false;
        result.qc_reason = sprintf('tier2_too_few_R7_pts:%d', n_r7);
        result.n_edge_points  = n_r7;
        result.n_rings_detected = (n_r7 > 0);
        result.diagnostics = struct('bg_info', bg_info, ...
                                    'edges',   edges, ...
                                    'sigma_psf_pix', sigma_psf_pix);
        result = fill_default_fields(result);
        return;
    end

    % ---- 5. 2 参数 lsqnonlin (scale 固定) ----
    scale_fixed   = abs(cfg.M_dimless) / cfg.p_um_per_pix;
    R7_fixed_pix  = cfg.A2_R_um(7) * scale_fixed;

    u_e = [edges.u_pix].';
    v_e = [edges.v_pix].';

    residual_fn = @(x) sqrt((u_e - x(1)).^2 + (v_e - x(2)).^2) - R7_fixed_pix;
    x0 = [u_init_pix; v_init_pix];

    opts = optimoptions('lsqnonlin', ...
        'Algorithm',         'levenberg-marquardt', ...
        'MaxIterations',     cfg.fit_lsqnonlin_max_iter, ...
        'StepTolerance',     cfg.fit_lsqnonlin_tol_x, ...
        'FunctionTolerance', cfg.fit_lsqnonlin_tol_fun, ...
        'Display',           'off');

    [x_fit, ~, residual, exitflag, ~, ~, J] = lsqnonlin(residual_fn, x0, [], [], opts);

    if exitflag <= 0
        result.qc_pass   = false;
        result.qc_reason = sprintf('tier2_lsqnonlin_fail:exitflag=%d', exitflag);
        result.n_edge_points    = n_r7;
        result.n_rings_detected = 1;
        result.diagnostics = struct('bg_info', bg_info, ...
                                    'edges',   edges, ...
                                    'sigma_psf_pix', sigma_psf_pix, ...
                                    'exitflag', exitflag);
        result = fill_default_fields(result);
        return;
    end

    % ---- 6. 3σ MAD trim + refit ----
    sigma_r_mad = 1.4826 * median(abs(residual - median(residual)));
    if sigma_r_mad > eps('double')
        keep_mask = abs(residual) <= 3 * sigma_r_mad;
        if sum(keep_mask) >= cfg.fit_outer_only_min_n_pts * 0.5 && ...
                sum(keep_mask) < numel(residual)
            u_ek = u_e(keep_mask);
            v_ek = v_e(keep_mask);
            resid_fn_k = @(x) sqrt((u_ek - x(1)).^2 + (v_ek - x(2)).^2) - R7_fixed_pix;
            x_fit_saved    = x_fit;
            residual_saved = residual;
            [x_fit, ~, residual, ef2, ~, ~, J2] = ...
                lsqnonlin(resid_fn_k, x_fit, [], [], opts);
            if ef2 > 0
                J = J2;
            else
                x_fit    = x_fit_saved;
                residual = residual_saved;
            end
        end
    end

    % ---- 7. 协方差 (QR-based) ----
    n_used   = numel(residual);
    dof      = max(1, n_used - 2);
    sigma_r2 = sum(residual.^2) / dof;

    J_full = full(J);
    [~, R_mat] = qr(J_full, 0);

    if size(R_mat, 1) < 2 || rcond(R_mat) < cfg.fit_qr_rcond_min
        result.qc_pass   = false;
        result.qc_reason = 'tier2_jacobian_ill_conditioned';
        result.n_edge_points    = n_used;
        result.n_rings_detected = 1;
        result.diagnostics = struct('bg_info', bg_info, ...
                                    'edges',   edges, ...
                                    'sigma_psf_pix', sigma_psf_pix);
        result = fill_default_fields(result);
        return;
    end

    Rinv  = R_mat \ eye(size(R_mat, 2));
    cov_x = (Rinv * Rinv') * sigma_r2;

    sigma_uc_pix = sqrt(max(cov_x(1, 1), 0));
    sigma_vc_pix = sqrt(max(cov_x(2, 2), 0));
    rms_fit_pix  = sqrt(mean(residual.^2));

    % ---- 8. Tier-2 放宽 QC ----
    rms_lim = cfg.qc_rms_fit_max_pix       * cfg.fit_outer_only_qc_rms_factor;
    sig_lim = cfg.qc_sigma_center_max_pix  * cfg.fit_outer_only_qc_sigma_factor;

    if rms_fit_pix > rms_lim
        qc_pass   = false;
        qc_reason = sprintf('tier2_rms_too_large:%.3f>%.3f', rms_fit_pix, rms_lim);
    elseif sigma_uc_pix > sig_lim || sigma_vc_pix > sig_lim
        qc_pass   = false;
        qc_reason = sprintf('tier2_sigma_too_large:u=%.4f,v=%.4f', ...
                            sigma_uc_pix, sigma_vc_pix);
    else
        qc_pass   = true;
        qc_reason = 'ok_degraded_R7_only';
    end

    % ---- 9. 输出 ----
    result.u_c_pix                   = x_fit(1);
    result.v_c_pix                   = x_fit(2);
    result.sigma_center_u_pix        = sigma_uc_pix;
    result.sigma_center_v_pix        = sigma_vc_pix;
    result.scale_pix_per_um          = scale_fixed;
    result.rms_fit_pix               = rms_fit_pix;
    result.n_edge_points             = n_used;
    result.n_rings_detected          = 1;
    result.n_rings_paired_unresolved = 0;
    result.qc_pass                   = qc_pass;
    result.qc_reason                 = qc_reason;
    result.diagnostics = struct( ...
        'bg_info',            bg_info, ...
        'edges',              edges, ...
        'sigma_psf_pix',      sigma_psf_pix, ...
        'sigma_in_focus_pix', sigma_in_focus_pix, ...
        'scale_fixed_pix_per_um', scale_fixed, ...
        'min_grad_eff_DN',    cfg.fit_edge_min_grad_DN          * sigma_in_focus_pix / max(sigma_psf_pix, sigma_in_focus_pix), ...
        'hw_eff_pix',         cfg.fit_edge_search_half_width_pix * max(1, sigma_psf_pix / sigma_in_focus_pix), ...
        'margin_eff_pix',     margin_eff, ...
        'exitflag',           exitflag);
end


% ============================================================
function result = fill_default_fields(result)
% Tier-2 失败路径默认填充, schema 与 fit_A2_center 一致.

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
