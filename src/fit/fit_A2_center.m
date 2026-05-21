function result = fit_A2_center(I_DN, u_init_pix, v_init_pix, cfg, z_mm)
% fit_A2_center  从 12-bit 局部 A2 图像反推同心圆中心和不确定度.
%
%   result = fit_A2_center(I_DN, u_init_pix, v_init_pix, cfg)
%   result = fit_A2_center(I_DN, u_init_pix, v_init_pix, cfg, z_mm)
%
% 接口契约: 严格按 PROJECT_BACKGROUND.md v0.1.1 第 5.2 节, 字段不可增减.
%
% 输入:
%   I_DN           uint16 (或 double) [N x N], 局部 12-bit 图 (0-4095)
%   u_init_pix     中心初值 u (1-based 局部坐标)
%   v_init_pix     中心初值 v
%   cfg            shared config (见 cfg_default.m)
%   z_mm           (可选) 当前帧离焦量 (mm). 传入时启用 Tier-2 R7-only 兜底:
%                  当 7 环检测因离焦失败 (too_few_rings) 时, 自动改为只用 R7
%                  + 标定 scale 做 2 参数拟合, qc_reason 标记为
%                  'ok_degraded_R7_only'. 实测使用时应传入对焦读数.
%
% 输出 result struct (字段顺序固定):
%   .u_c_pix
%   .v_c_pix
%   .sigma_center_u_pix
%   .sigma_center_v_pix
%   .scale_pix_per_um
%   .rms_fit_pix
%   .n_edge_points
%   .n_rings_detected
%   .n_rings_paired_unresolved
%   .qc_pass
%   .qc_reason
%   .diagnostics             (struct, 含 bg_info, exitflag, 等)
%
% 算法流程 (10 步, 按 PROMPT_FIT_SIDE):
%   Step 1: 边界 & 饱和 QC
%   Step 2: 背景平面拟合
%   Step 3: 计算正特征信号 S = B - I
%   Step 4: 沿径向提取 7 圆边缘点 (含 R5/R6 paired-edge 处理)
%   Step 5: 环检出统计 + 最少环数 QC
%   Step 6: lsqnonlin 同心圆主拟合 ([u_c, v_c, scale])
%   Step 7: 3σ 残差剔除后重拟合一次
%   Step 8: 协方差估计 (QR-based, 严禁 inv)
%   Step 9: 残差 RMS + 最终 QC
%   Step 10: 填充输出结构
%
% 不使用 inv(); cov 计算用 R \ eye (QR 路径).
% 不使用 Statistics Toolbox.
%
% v0.1.1, 2026-05-19.

    if nargin < 5, z_mm = NaN; end

    result = struct();

    % ============================================================
    % Step 1: 边界 & 饱和 QC
    % ============================================================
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

    % ============================================================
    % Step 2: 背景平面拟合
    % ============================================================
    R_nominal_pix = cfg.A2_R_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;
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

    % ============================================================
    % Step 3: 正特征信号
    % ============================================================
    S = B_DN - I_DN_d;   % A2 暗特征 → S>0 在特征区

    % ============================================================
    % Step 4: 边缘提取
    % ============================================================
    edges = extract_radial_edges(S, u_init_pix, v_init_pix, R_nominal_pix, cfg);

    % ============================================================
    % Step 5: 环检出统计
    % ============================================================
    if isempty(edges)
        n_rings_detected = 0;
        edge_ids_unique  = [];
    else
        edge_ids_unique  = unique([edges.edge_idx]);
        n_rings_detected = numel(edge_ids_unique);
    end

    % R5/R6 中有几个未检出 (任何缺失 - 不论 missing 还是 paired_unresolved -
    % 都计入 paired_unresolved 上限, v0.1 简化处理)
    missing_in_paired = setdiff(cfg.fit_paired_indices, edge_ids_unique);
    n_paired_unresolved = numel(missing_in_paired);

    if n_rings_detected < cfg.fit_min_rings_required
        % ---- Tier-2 兜底: R7-only fit (scale 固定) ----
        if isfield(cfg, 'fit_outer_only_enabled') && cfg.fit_outer_only_enabled ...
                && isfinite(z_mm)
            result_t2 = fit_R7_only(I_DN, u_init_pix, v_init_pix, cfg, z_mm);
            if result_t2.qc_pass
                % 把 Tier-1 失败原因塞进 diagnostics, 便于追溯
                result_t2.diagnostics.tier1_fail_reason = sprintf('too_few_rings:%d', ...
                                                                  n_rings_detected);
                result_t2.diagnostics.tier1_edges       = edges;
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

    % ============================================================
    % Step 6: lsqnonlin 主拟合
    % 变量: x = [u_c, v_c, scale_pix_per_um]
    % 几何含义: 对每个边缘点, 残差 = 点到中心距离 (pix) 减去 scale*R_m_um (pix);
    %          所有 7 环共享同一中心 (u_c, v_c) 和同一标定 scale;
    %          weight 来自 paired_resolved 折减或 single 路径全权重.
    % ============================================================
    % 初值: 中心用调用方传入的初值, scale 用 |M|/p 标定值
    x0 = [u_init_pix; v_init_pix; abs(cfg.M_dimless) / cfg.p_um_per_pix];

    % 把 edges struct array 拍成列向量, 便于一次性向量化残差计算
    u_e    = [edges.u_pix]';
    v_e    = [edges.v_pix]';
    R_m_um = cfg.A2_R_um([edges.edge_idx])';
    w_e    = [edges.weight]';

    % 残差函数: sqrt(w) * (radial_dist - scale * R_m_um)
    % 取 sqrt(w) 是为了把权重并入 lsqnonlin 内部的最小二乘 || r ||^2 (= sum w_k * e_k^2)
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

    % ============================================================
    % Step 7: Huber 后处理 — 3σ 残差剔除, 重拟合一次
    % ============================================================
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

    % ============================================================
    % Step 8: 协方差估计 (QR-based, 不用 inv)
    % ============================================================
    n_used = numel(residual);
    dof    = max(1, n_used - 3);
    sigma_r2 = sum(residual.^2) / dof;

    % J 可能是稀疏的, 用 full() 转密集再 QR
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

    % 协方差 cov_x = (J'J)^-1 * sigma_r^2.
    % 因 J = Q*R (经济型 QR), 故 J'J = R'R, 即 (J'J)^-1 = R^-1 * (R')^-1 = Rinv * Rinv'.
    % 用左除 (R \ eye) 求 Rinv, 全程不调用 inv() (硬性规则 §11-9).
    Rinv_eye = R_mat \ eye(size(R_mat, 2));
    cov_x    = (Rinv_eye * Rinv_eye') * sigma_r2;

    sigma_uc_pix = sqrt(max(cov_x(1, 1), 0));
    sigma_vc_pix = sqrt(max(cov_x(2, 2), 0));

    % ============================================================
    % Step 9: 残差 RMS, 最终 QC
    % ============================================================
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

    % ============================================================
    % Step 10: 输出
    % ============================================================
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
        'sigma_r_mad',        sigma_r_mad);
end


% ============================================================
%  内部辅助
% ============================================================
function result = fill_default_fields(result)
% 失败路径默认填充, 确保 struct schema 不变.
% 不覆盖已存在字段 (qc_pass, qc_reason 必须由调用方设).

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
