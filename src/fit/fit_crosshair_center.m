function result = fit_crosshair_center(I_DN, u_init_pix, v_init_pix, ...
                                       feature_spec, cfg, z_mm)
% fit_crosshair_center  B 类十字线 (B1..B5) 中心拟合
%
% 算法 (横纵投影 + 边缘对拟合):
%   1. 边界 & 饱和 QC
%   2. 背景平面拟合 (feature_mask 覆盖整个十字)
%   3. S = B - I (暗特征 → S > 0)
%   4. 在以 (u_init, v_init) 为中心的 ROI 内, 沿 u 求和得 1-D v-profile,
%      沿 v 求和得 1-D u-profile
%   5. 1-D 边缘检测: 单线模式期望每个 profile 有 1 升沿 + 1 降沿 (2 边);
%      双线模式期望 2 升沿 + 2 降沿 (4 边, 交替), 检测后:
%        - 4 边 → paired_resolved: 取 4 边均值 = 十字中心
%        - 2 边 → paired_unresolved → Tier-2 兜底: 单峰中心 (qc_reason = ok_degraded_unresolved_pair)
%        - 其他 → QC 失败
%   6. 投影质心精化: 在检测到的边缘 ROI 内做 ∑(x·S)/∑S, 输出 u_c/v_c
%   7. σ 估计: 投影上的二阶矩 / sqrt(n_pix_used)
%
% 输入:
%   I_DN           uint16/double [N x N]
%   u_init_pix     中心初值 u
%   v_init_pix     中心初值 v
%   feature_spec   build_feature_spec(name, cfg) 输出, 必须 type='crosshair'
%   cfg            struct
%   z_mm           (可选) 离焦量, 仅用于 diagnostics
%
% 输出 result (字段顺序对齐 fit_A2_center, 缺省字段补 NaN/0):
%   .u_c_pix
%   .v_c_pix
%   .sigma_center_u_pix
%   .sigma_center_v_pix
%   .scale_pix_per_um               (固定 = |M|/p)
%   .rms_fit_pix                    (边缘位置残差 RMS)
%   .n_edge_points                  (4 = paired_resolved, 2 = degraded)
%   .n_rings_detected               (1 if any signal, 0 if none — B 类没有"环"概念)
%   .n_rings_paired_unresolved      (1 if degraded, 0 if resolved)
%   .qc_pass
%   .qc_reason                      'ok' | 'ok_degraded_unresolved_pair' | failure reasons
%   .diagnostics

    if nargin < 6, z_mm = NaN; end

    assert(strcmp(feature_spec.type, 'crosshair'), ...
        'fit_crosshair_center: feature_spec.type must be ''crosshair''');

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
    % feature_mask 覆盖十字外接矩形 + margin
    half_len_pix = (feature_spec.length_um / 2) * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    if feature_spec.gap_um > 0
        % 双线最外缘的横向半宽 = (linewidth + gap)/2 + linewidth/2 = linewidth + gap/2
        half_width_um = feature_spec.linewidth_um + feature_spec.gap_um / 2;
    else
        half_width_um = feature_spec.linewidth_um / 2;
    end
    half_width_pix = half_width_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;

    margin_pix = cfg.feature_mask_margin_pix;
    [U_grid, V_grid] = meshgrid(1:N, 1:N);
    du_pix = U_grid - u_init_pix;
    dv_pix = V_grid - v_init_pix;

    % 十字 mask: 水平臂矩形 ∪ 垂直臂矩形
    in_horiz = (abs(dv_pix) <= half_width_pix + margin_pix) ...
             & (abs(du_pix) <= half_len_pix + margin_pix);
    in_vert  = (abs(du_pix) <= half_width_pix + margin_pix) ...
             & (abs(dv_pix) <= half_len_pix + margin_pix);
    feature_mask = in_horiz | in_vert;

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

    % Step 4: 投影. ROI 沿臂长方向 = [-half_len-margin, +half_len+margin].
    %   I_row(v) = sum_{u in horiz arm} S(v, u): 突出"水平臂"信息 (在 v 轴上的厚度结构)
    %   I_col(u) = sum_{v in vert  arm} S(v, u): 突出"垂直臂"信息 (在 u 轴上的厚度结构)
    u_lo = max(1, floor(u_init_pix - half_len_pix - margin_pix));
    u_hi = min(N, ceil (u_init_pix + half_len_pix + margin_pix));
    v_lo = max(1, floor(v_init_pix - half_len_pix - margin_pix));
    v_hi = min(N, ceil (v_init_pix + half_len_pix + margin_pix));

    % 水平臂仅 ROI 内的 u 段, v 全 ROI (用于在 v 上找水平臂边缘)
    S_horiz_roi = S(v_lo:v_hi, u_lo:u_hi);
    I_row_v = sum(S_horiz_roi, 2);    % v 索引的 1-D profile

    % 垂直臂同理
    I_col_u = sum(S_horiz_roi, 1).';  % u 索引

    % 在 v 上找水平臂边缘 (升沿 + 降沿)
    [v_c_pix, sigma_v_proj_pix, n_edges_v, status_v, edges_v_info] = ...
        fit_arm_center(I_row_v, v_lo, half_width_pix, feature_spec, cfg);

    % 在 u 上找垂直臂边缘
    [u_c_pix, sigma_u_proj_pix, n_edges_u, status_u, edges_u_info] = ...
        fit_arm_center(I_col_u, u_lo, half_width_pix, feature_spec, cfg);

    % Step 5: QC + 兜底状态判定
    if isnan(u_c_pix) || isnan(v_c_pix)
        result.qc_pass   = false;
        result.qc_reason = sprintf('crosshair_no_edges:u_status=%s,v_status=%s', ...
                                   status_u, status_v);
        result.diagnostics = struct('bg_info', bg_info, ...
                                    'edges_v', edges_v_info, 'edges_u', edges_u_info);
        result = fill_default_fields(result);
        return;
    end

    is_double = feature_spec.gap_um > 0;
    degraded = false;
    if is_double
        % 双线: 期望两轴都 paired_resolved (4 edges each)
        if strcmp(status_u, 'paired_resolved') && strcmp(status_v, 'paired_resolved')
            qc_reason = 'ok';
        elseif (strcmp(status_u, 'single_blob') || strcmp(status_v, 'single_blob')) ...
                && cfg.fit_outer_only_enabled
            qc_reason = 'ok_degraded_unresolved_pair';
            degraded  = true;
        else
            result.qc_pass = false;
            result.qc_reason = sprintf('crosshair_status_invalid:u=%s,v=%s', ...
                                       status_u, status_v);
            result.diagnostics = struct('bg_info', bg_info, ...
                                        'edges_v', edges_v_info, 'edges_u', edges_u_info);
            result = fill_default_fields(result);
            return;
        end
    else
        % 单线: 两轴都应是 single_resolved (2 edges)
        if strcmp(status_u, 'single_resolved') && strcmp(status_v, 'single_resolved')
            qc_reason = 'ok';
        else
            result.qc_pass = false;
            result.qc_reason = sprintf('crosshair_single_invalid:u=%s,v=%s', ...
                                       status_u, status_v);
            result.diagnostics = struct('bg_info', bg_info, ...
                                        'edges_v', edges_v_info, 'edges_u', edges_u_info);
            result = fill_default_fields(result);
            return;
        end
    end

    % Step 6: 边缘位置残差 RMS (沿两轴合并, 衡量边缘对称性)
    rms_fit_pix = sqrt(mean([edges_v_info.resid_pix_sq; edges_u_info.resid_pix_sq]));

    % Step 7: 最终 QC
    qc_pass = true;
    if degraded
        rms_lim = cfg.qc_rms_fit_max_pix      * cfg.fit_outer_only_qc_rms_factor;
        sig_lim = cfg.qc_sigma_center_max_pix * cfg.fit_outer_only_qc_sigma_factor;
    else
        rms_lim = cfg.qc_rms_fit_max_pix;
        sig_lim = cfg.qc_sigma_center_max_pix;
    end

    if rms_fit_pix > rms_lim
        qc_pass = false;
        qc_reason = sprintf('crosshair_rms_too_large:%.3f>%.3f', rms_fit_pix, rms_lim);
    elseif sigma_u_proj_pix > sig_lim || sigma_v_proj_pix > sig_lim
        qc_pass = false;
        qc_reason = sprintf('crosshair_sigma_too_large:u=%.4f,v=%.4f', ...
                            sigma_u_proj_pix, sigma_v_proj_pix);
    end

    % 输出 schema 与 fit_A2_center 一致
    result.u_c_pix                       = u_c_pix;
    result.v_c_pix                       = v_c_pix;
    result.sigma_center_u_pix            = sigma_u_proj_pix;
    result.sigma_center_v_pix            = sigma_v_proj_pix;
    result.scale_pix_per_um              = abs(cfg.M_dimless) / cfg.p_um_per_pix;
    result.rms_fit_pix                   = rms_fit_pix;
    result.n_edge_points                 = n_edges_u + n_edges_v;
    result.n_rings_detected              = (n_edges_u > 0) + (n_edges_v > 0);
    result.n_rings_paired_unresolved     = double(degraded);
    result.qc_pass                       = qc_pass;
    result.qc_reason                     = qc_reason;
    result.diagnostics = struct( ...
        'bg_info',                bg_info, ...
        'edges_v',                edges_v_info, ...
        'edges_u',                edges_u_info, ...
        'status_u',               status_u, ...
        'status_v',               status_v, ...
        'feature_name',           feature_spec.name, ...
        'z_mm',                   z_mm);
end


% ============================================================
function [c_pix, sigma_proj_pix, n_edges, status, info] = ...
            fit_arm_center(profile, idx_offset, half_width_pix, feature_spec, cfg)
% 在 1-D profile 上对一条十字臂做边缘对检测 + 中心估计
%
% 输入:
%   profile         [M x 1] 1-D profile (S 投影, 暗 → 正)
%   idx_offset      profile(1) 对应原图的 (v_lo-1) 或 (u_lo-1) (使返回索引为全图 1-based)
%   half_width_pix  臂厚半宽 (单线 = linewidth/2; 双线 = linewidth+gap/2)
%   feature_spec    含 .gap_um / .linewidth_um
%   cfg             用 .fit_edge_min_grad_DN
%
% 输出:
%   c_pix           中心位置 (全图 1-based)
%   sigma_proj_pix  投影上的 σ 估计 (pix)
%   n_edges         检测到的边缘总数
%   status          'paired_resolved' | 'single_blob' | 'single_resolved' | 'fail'
%   info            struct: .edges_x_sub, .resid_pix_sq, .peak_amp, ...

    info = struct('edges_x_sub', [], 'resid_pix_sq', [], 'peak_amp', NaN, ...
                  'profile_max_DN', max(profile));

    is_double = feature_spec.gap_um > 0;

    % 梯度阈值: 用 cfg.fit_edge_min_grad_DN, 但 profile 是"求和", 量级 ~ ROI_width × min_grad.
    % 这里用峰值的 10% 作自适应阈, 更鲁棒.
    min_grad_DN = max(cfg.fit_edge_min_grad_DN, max(abs(diff(profile))) * 0.1);

    % 不做额外平滑: PSF 卷积 + 投影求和已经平均了垂直方向的噪声, 再平滑会让
    % 细线 (B1: 2.5 pix lw + 5 pix gap) 的两线峰彼此粘连.
    smooth_r = 0;
    edges = extract_1d_edges(profile, min_grad_DN, smooth_r);

    if isempty(edges)
        c_pix = NaN; sigma_proj_pix = NaN; n_edges = 0;
        status = 'fail';
        return;
    end

    % 升沿 / 降沿 列表
    rise_x = [edges([edges.sign] == +1).x_sub];
    fall_x = [edges([edges.sign] == -1).x_sub];
    rise_v = [edges([edges.sign] == +1).grad_val];
    fall_v = [edges([edges.sign] == -1).grad_val];

    n_edges = numel(edges);

    if is_double
        % 期望 2 rise + 2 fall, 交替 (rise, fall, rise, fall)
        if numel(rise_x) >= 2 && numel(fall_x) >= 2
            % 取最强 2 个 rise + 2 个 fall
            [~, ix_r] = sort(rise_v, 'descend');
            [~, ix_f] = sort(fall_v, 'ascend');   % fall_v 是负数, ascend = 最负在前
            rise_top2 = sort(rise_x(ix_r(1:2)));
            fall_top2 = sort(fall_x(ix_f(1:2)));

            % 配对成两条暗条: bar1 (rise_top2(1) → fall_top2(1)), bar2 (rise_top2(2) → fall_top2(2))
            % 但需要 rise < fall 才是一条暗条 (S>0 在暗区, 升沿是 S 从 0 上升, 降沿是 S 回落)
            % 实际几何: S = B - I, 暗特征处 S 是高峰. 投影是 ∑S(横向), 在 ROI 内本身就是 plateau.
            % 一条暗条贡献一个 S 的正峰, 其两侧 = 升沿 (左) + 降沿 (右).
            % 双线 = 两个正峰, 共 2 rise + 2 fall, 顺序 r1, f1, r2, f2.

            % 排序的 rise_top2/fall_top2 都是 (left, right)
            bar1_center = (rise_top2(1) + fall_top2(1)) / 2;
            bar2_center = (rise_top2(2) + fall_top2(2)) / 2;

            % 期望两条 bar 的中心间距 = linewidth + gap (=另一种说法的两线中心间距)
            expected_pair_center_gap_pix = (feature_spec.linewidth_um + feature_spec.gap_um) ...
                                            * abs(cfg.M_dimless) / cfg.p_um_per_pix;
            measured_pair_gap = abs(bar2_center - bar1_center);

            % 容差 ±30% (PSF + 量化)
            if abs(measured_pair_gap - expected_pair_center_gap_pix) ...
                    < 0.3 * expected_pair_center_gap_pix + 1
                % paired_resolved
                c_pix = (bar1_center + bar2_center) / 2 + idx_offset;

                % σ 估计: 四个边缘到名义位置的偏差 RMS / sqrt(4)
                % 名义 4 边缘位置 (相对 c_pix - idx_offset):
                lw_pix  = feature_spec.linewidth_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;
                gap_pix = feature_spec.gap_um      * abs(cfg.M_dimless) / cfg.p_um_per_pix;
                bar_off = (lw_pix + gap_pix) / 2;
                bar_half_lw = lw_pix / 2;

                c_local = c_pix - idx_offset;
                nominal_edges = [c_local - bar_off - bar_half_lw, ...   % bar1 left rise
                                 c_local - bar_off + bar_half_lw, ...   % bar1 right fall
                                 c_local + bar_off - bar_half_lw, ...   % bar2 left rise
                                 c_local + bar_off + bar_half_lw];      % bar2 right fall
                meas_edges    = [rise_top2(1), fall_top2(1), rise_top2(2), fall_top2(2)];
                resid_pix_sq  = (meas_edges - nominal_edges).^2;
                sigma_proj_pix = sqrt(sum(resid_pix_sq) / max(1, numel(resid_pix_sq) - 2)) ...
                                  / sqrt(numel(resid_pix_sq));

                info.edges_x_sub  = meas_edges + idx_offset;
                info.resid_pix_sq = resid_pix_sq(:);
                info.peak_amp     = max(abs([rise_v(:); fall_v(:)]));

                status = 'paired_resolved';
                return;
            end
        end

        % Fallback: 单峰 / single_blob — 把所有 rise 取最强 + 所有 fall 取最强 (最外侧)
        if ~isempty(rise_x) && ~isempty(fall_x)
            [~, irmax] = max(rise_v);
            [~, ifmin] = min(fall_v);
            r_strong = rise_x(irmax);
            f_strong = fall_x(ifmin);
            if f_strong > r_strong
                c_pix = (r_strong + f_strong) / 2 + idx_offset;

                meas_edges = [r_strong, f_strong];
                % 兜底名义: 单宽度 = linewidth + gap + linewidth (两线粘连)
                nominal_half_pix = (feature_spec.linewidth_um + feature_spec.gap_um) ...
                                    * abs(cfg.M_dimless) / cfg.p_um_per_pix;
                c_local = c_pix - idx_offset;
                nominal_edges = [c_local - nominal_half_pix / 2, ...
                                 c_local + nominal_half_pix / 2];
                resid_pix_sq = (meas_edges - nominal_edges).^2;
                sigma_proj_pix = sqrt(sum(resid_pix_sq) / max(1, numel(resid_pix_sq) - 1)) ...
                                  / sqrt(numel(resid_pix_sq));

                info.edges_x_sub  = meas_edges + idx_offset;
                info.resid_pix_sq = resid_pix_sq(:);
                info.peak_amp     = max(abs([rise_v(irmax); fall_v(ifmin)]));

                status = 'single_blob';
                return;
            end
        end

        c_pix = NaN; sigma_proj_pix = NaN;
        status = 'fail';
        return;

    else
        % 单线: 期望 1 rise + 1 fall
        if ~isempty(rise_x) && ~isempty(fall_x)
            [~, irmax] = max(rise_v);
            [~, ifmin] = min(fall_v);
            r_strong = rise_x(irmax);
            f_strong = fall_x(ifmin);
            if f_strong > r_strong
                c_pix = (r_strong + f_strong) / 2 + idx_offset;

                meas_edges = [r_strong, f_strong];
                lw_pix = feature_spec.linewidth_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;
                c_local = c_pix - idx_offset;
                nominal_edges = [c_local - lw_pix / 2, c_local + lw_pix / 2];
                resid_pix_sq = (meas_edges - nominal_edges).^2;
                sigma_proj_pix = sqrt(sum(resid_pix_sq) / max(1, numel(resid_pix_sq) - 1)) ...
                                  / sqrt(numel(resid_pix_sq));

                info.edges_x_sub  = meas_edges + idx_offset;
                info.resid_pix_sq = resid_pix_sq(:);
                info.peak_amp     = max(abs([rise_v(irmax); fall_v(ifmin)]));

                status = 'single_resolved';
                return;
            end
        end

        c_pix = NaN; sigma_proj_pix = NaN;
        status = 'fail';
        return;
    end
end


% ============================================================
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
