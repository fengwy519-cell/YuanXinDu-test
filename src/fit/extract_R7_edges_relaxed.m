function edges = extract_R7_edges_relaxed(S, u_c_init, v_c_init, R7_pix, ...
        sigma_psf_pix, sigma_in_focus_pix, cfg)
% extract_R7_edges_relaxed  仅检测 A2 第 7 环 (最外边缘), 阈值/窗口按 σ_PSF 缩放.
%
% 用于 fit_A2_center 的 Tier-2 兜底: 当 7 环检测因离焦失败时, 改为只检测 R7.
% R7 是 "暗特征→白背景" 边缘, 对比度最大且外侧无邻环, 离焦下仍最易检出.
%
% 输入:
%   S                  正特征信号 (B_DN - I_DN), 暗特征 → S > 0
%   u_c_init, v_c_init 中心初值 (1-based)
%   R7_pix             R7 名义半径 (pix), = cfg.A2_R_um(7) × |M| / p_um_per_pix
%   sigma_psf_pix      当前 σ_PSF (sensor pix), 由 compute_psf_sigma(z, cfg) 给出
%   sigma_in_focus_pix 在焦 σ_PSF (sensor pix), 由 compute_psf_sigma(0, cfg) 给出
%   cfg                shared config
%
% 自适应缩放规则 (Gaussian-blurred step edge 模型):
%   - 峰幅值 ∝ ΔDN / σ_PSF  → min_grad_eff = min_grad × σ_focus / max(σ_psf, σ_focus)
%   - 峰宽   ∝ σ_PSF        → hw_eff       = hw × max(1, σ_psf / σ_focus)
%
% 输出 edges struct array, 与 extract_radial_edges 同 schema, 所有 edge_idx = 7.

    [Ny, Nx] = size(S);

    sigma_psf_eff = max(sigma_psf_pix,    sigma_in_focus_pix);
    grad_scale    = sigma_in_focus_pix / sigma_psf_eff;
    hw_scale      = max(1.0, sigma_psf_pix / sigma_in_focus_pix);

    min_grad_eff = cfg.fit_edge_min_grad_DN          * grad_scale;
    hw_eff       = cfg.fit_edge_search_half_width_pix * hw_scale;
    dr           = cfg.fit_edge_radial_step_pix;
    n_angles     = cfg.fit_edge_num_angles;

    theta_arr = (0:(n_angles-1)).' * (2*pi/n_angles);

    R_max_pix = R7_pix + 1.5 * hw_eff;
    R_min_pix = max(0, R7_pix - 1.5 * hw_eff);
    r_grid    = (R_min_pix : dr : R_max_pix).';
    r_grad    = (r_grid(1:end-1) + r_grid(2:end)) / 2;

    edges_template = struct( ...
        'u_pix',                  NaN, ...
        'v_pix',                  NaN, ...
        'R_assigned_pix',         NaN, ...
        'edge_idx',               0,   ...
        'angle_rad',              NaN, ...
        'edge_strength',          NaN, ...
        'gradient_direction_str', '',  ...
        'paired_status_str',      '',  ...
        'paired_with_idx',        NaN, ...
        'weight',                 NaN);
    edges_buf = repmat(edges_template, n_angles, 1);
    n_edges = 0;

    for k = 1:n_angles
        th = theta_arr(k);
        u_line = u_c_init + r_grid * cos(th);
        v_line = v_c_init + r_grid * sin(th);

        % 出界判断
        if any(u_line < 1) || any(u_line > Nx) || ...
           any(v_line < 1) || any(v_line > Ny)
            % 部分出界仍尝试 (interp2 会返回 NaN), 由下面 nan 检查处理
        end

        S_prof = interp2(S, u_line, v_line, 'linear', NaN);
        if all(isnan(S_prof)), continue; end

        grad = diff(S_prof) / dr;

        % 限定在 [R7 - hw_eff, R7 + hw_eff] 内查找 (E7 sign = -1, S 沿径向递减)
        in_win = (r_grad >= R7_pix - hw_eff) & (r_grad <= R7_pix + hw_eff);
        if ~any(in_win), continue; end

        grad_win = grad;
        grad_win(~in_win) = NaN;

        % E7: 找最深的极小 (S decreasing → grad < 0)
        [val, idx] = min(grad_win);
        if ~isfinite(val) || val > -min_grad_eff
            continue;
        end

        % 抛物线亚像素精化
        if idx > 1 && idx < numel(grad)
            ym1 = grad(idx - 1);
            y0  = grad(idx);
            yp1 = grad(idx + 1);
            denom = ym1 - 2*y0 + yp1;
            if all(isfinite([ym1, y0, yp1])) && abs(denom) > eps('double')
                delta = 0.5 * (ym1 - yp1) / denom;
                if delta >  1, delta =  1; end
                if delta < -1, delta = -1; end
                r_ref = r_grad(idx) + delta * dr;
            else
                r_ref = r_grad(idx);
            end
        else
            r_ref = r_grad(idx);
        end

        u_pt = u_c_init + r_ref * cos(th);
        v_pt = v_c_init + r_ref * sin(th);

        n_edges = n_edges + 1;
        edges_buf(n_edges).u_pix                  = u_pt;
        edges_buf(n_edges).v_pix                  = v_pt;
        edges_buf(n_edges).R_assigned_pix         = R7_pix;
        edges_buf(n_edges).edge_idx               = 7;
        edges_buf(n_edges).angle_rad              = th;
        edges_buf(n_edges).edge_strength          = abs(val);
        edges_buf(n_edges).gradient_direction_str = 'decreasing';
        edges_buf(n_edges).paired_status_str      = 'single';
        edges_buf(n_edges).paired_with_idx        = NaN;
        edges_buf(n_edges).weight                 = 1.0;
    end

    if n_edges == 0
        edges = edges_template([]);
    else
        edges = edges_buf(1:n_edges);
    end
end
