function edges = extract_radial_edges(S, u_c_init, v_c_init, R_nominal_pix, cfg)
% extract_radial_edges  对正特征信号 S 沿径向逐角度提取 A2 七圆边缘点.
%
%   edges = extract_radial_edges(S, u_c_init, v_c_init, R_nominal_pix, cfg)
%
% 输入:
%   S             [Ny x Nx] double, 正特征信号 (B_DN - I_DN), 暗特征 → S>0
%   u_c_init      double, 中心初值 (u, 列, 1-based)
%   v_c_init      double, 中心初值 (v, 行)
%   R_nominal_pix [1 x 7] 7 个名义半径 (pix), 按由小到大顺序
%   cfg           struct, 用到字段:
%                   cfg.fit_edge_num_angles
%                   cfg.fit_edge_search_half_width_pix
%                   cfg.fit_edge_radial_step_pix
%                   cfg.fit_edge_min_grad_DN
%                   cfg.fit_paired_indices         (默认 [5,6])
%                   cfg.fit_paired_min_gap_pix
%                   cfg.fit_paired_max_gap_pix
%                   cfg.fit_paired_weight_factor
%
% 输出:
%   edges  struct array, 每个元素一个边缘采样点:
%     .u_pix                   亚像素位置 (u)
%     .v_pix                   亚像素位置 (v)
%     .R_assigned_pix          所归属环的名义半径 (pix)
%     .edge_idx                1..7
%     .angle_rad               采样角度
%     .edge_strength           |梯度| (DN/pix 当量)
%     .gradient_direction_str  'increasing' | 'decreasing'  (S 沿径向)
%     .paired_status_str       'single'|'paired_resolved'|'paired_unresolved'|'missing'
%     .paired_with_idx         配对方的 edge_idx (paired_resolved 才有意义, 否则 NaN)
%     .weight                  1.0 (single) 或 cfg.fit_paired_weight_factor (paired_resolved)
%
% 符号约定 (S = B - I 上的径向梯度方向):
%   - S 沿径向递减 (decreasing): I 沿径向 dark → bright
%   - S 沿径向递增 (increasing): I 沿径向 bright → dark
%   - A2 几何 由小到大 8 个色块: dark, bright, dark, bright, dark, bright, dark, 背景白
%     对应 7 个边缘在 S 上预期符号 (递增侧 - 内侧):
%       E1: dark→bright  → S 递减 → -1
%       E2: bright→dark  → S 递增 → +1
%       E3: -1   E4: +1   E5: -1   E6: +1   E7: -1
%   - 注: cfg.A2_edge_polarity_str 的 E7 条目可能与几何不一致,
%         本函数 不依赖 cfg.A2_edge_polarity_str, 按上述硬编码符号判定.
%
% R5/R6 paired-edge (v0.1.1 简化版):
%   Case A: 检到 ≥2 峰, 符号交替 (内 -1, 外 +1), 距离 ∈ [min_gap, max_gap]
%             → paired_resolved, weight = cfg.fit_paired_weight_factor
%   Case B: 检到 1 峰, 或 ≥2 峰但符号/距离不满足
%             → paired_unresolved, 两边缘均不加入 edges (禁止单峰复用)
%   Case C: 检到 0 峰 → missing, 两边缘均不加入 edges
%
% v0.1.1, 2026-05-19.

    % ------------------------------------------------------------
    % 0. 参数预处理
    % ------------------------------------------------------------
    [Ny, Nx] = size(S);

    n_angles  = cfg.fit_edge_num_angles;
    hw_pix    = cfg.fit_edge_search_half_width_pix;
    dr        = cfg.fit_edge_radial_step_pix;
    min_grad  = cfg.fit_edge_min_grad_DN;
    paired_idx          = cfg.fit_paired_indices;        % [5, 6]
    paired_min_gap_pix  = cfg.fit_paired_min_gap_pix;
    paired_max_gap_pix  = cfg.fit_paired_max_gap_pix;
    paired_w            = cfg.fit_paired_weight_factor;

    assert(numel(R_nominal_pix) == 7, ...
        'extract_radial_edges: R_nominal_pix must be length 7');
    assert(numel(paired_idx) == 2 && all(paired_idx == [5, 6]), ...
        'extract_radial_edges: v0.1.1 paired_indices must be [5, 6]');

    % S 沿径向预期符号 (按几何硬编码, 见函数头注释)
    expected_sign_S = [-1, +1, -1, +1, -1, +1, -1];

    % 径向采样点
    R_max_pix = R_nominal_pix(end) + 2 * hw_pix;
    r_grid    = (0 : dr : R_max_pix).';     % 列向量
    n_r       = numel(r_grid);

    % 梯度位置网格 (中心差分位置, 与 diff() 相邻点中点)
    r_grad    = (r_grid(1:end-1) + r_grid(2:end)) / 2;

    % 角度网格 (等角度分布, 不包含 2π 重复)
    theta_arr = (0 : (n_angles - 1)).' * (2 * pi / n_angles);

    % 角度类索引 → 哪些边缘走 single 路径
    single_idx_list = setdiff(1:7, paired_idx);   % [1,2,3,4,7]

    % ------------------------------------------------------------
    % 1. 预分配 edges (上限 7 * n_angles, 之后截断)
    % ------------------------------------------------------------
    edges_template = struct( ...
        'u_pix',                  NaN, ...
        'v_pix',                  NaN, ...
        'R_assigned_pix',         NaN, ...
        'edge_idx',               0, ...
        'angle_rad',              NaN, ...
        'edge_strength',          NaN, ...
        'gradient_direction_str', '', ...
        'paired_status_str',      '', ...
        'paired_with_idx',        NaN, ...
        'weight',                 NaN);

    max_edges = 7 * n_angles;
    edges_buf = repmat(edges_template, max_edges, 1);
    n_edges   = 0;

    % ------------------------------------------------------------
    % 2. 对每个角度处理
    % ------------------------------------------------------------
    for k = 1:n_angles

        th = theta_arr(k);
        cos_th = cos(th);
        sin_th = sin(th);

        u_line = u_c_init + r_grid * cos_th;
        v_line = v_c_init + r_grid * sin_th;

        % 径向 profile (interp2, NaN 表示出界)
        S_profile = interp2(S, u_line, v_line, 'linear', NaN);

        % 径向梯度 (DN per pix), 端到端 diff / dr
        grad_profile = diff(S_profile) / dr;

        % NaN 处理: 在 NaN 邻近的梯度位置也置 NaN
        bad_mask = isnan(grad_profile);
        if all(bad_mask)
            continue;   % 该角度完全出界, 跳过
        end

        % 全局峰检测: 找所有 local extrema 及其符号
        [peak_r_arr, peak_val_arr, peak_sign_arr] = ...
            local_find_extrema(r_grad, grad_profile, min_grad);

        if isempty(peak_r_arr)
            % 全无强峰 → 该角度全部边缘 missing
            continue;
        end

        % 标记已被 single 路径占用的峰索引, 避免之后 R5/R6 误用
        used_peak_mask = false(size(peak_r_arr));

        % ------------------------------------------------------------
        % 2a. Single edges: E1, E2, E3, E4, E7
        % ------------------------------------------------------------
        for m = single_idx_list
            R_m = R_nominal_pix(m);
            sgn_m = expected_sign_S(m);

            % 候选: 峰位置在 [R_m - hw, R_m + hw], 符号匹配
            cand_mask = (peak_r_arr >= R_m - hw_pix) ...
                      & (peak_r_arr <= R_m + hw_pix) ...
                      & (peak_sign_arr == sgn_m) ...
                      & ~used_peak_mask;

            if ~any(cand_mask)
                continue;
            end

            % 取最强匹配 (|val| 最大)
            cand_idx = find(cand_mask);
            [~, best_local] = max(abs(peak_val_arr(cand_idx)));
            best_idx = cand_idx(best_local);

            % 抛物线精化
            r_refined = parabolic_refine(r_grad, grad_profile, ...
                                         peak_r_arr(best_idx), sgn_m);

            u_pt = u_c_init + r_refined * cos_th;
            v_pt = v_c_init + r_refined * sin_th;

            n_edges = n_edges + 1;
            edges_buf(n_edges).u_pix                  = u_pt;
            edges_buf(n_edges).v_pix                  = v_pt;
            edges_buf(n_edges).R_assigned_pix         = R_m;
            edges_buf(n_edges).edge_idx               = m;
            edges_buf(n_edges).angle_rad              = th;
            edges_buf(n_edges).edge_strength          = abs(peak_val_arr(best_idx));
            if sgn_m > 0
                edges_buf(n_edges).gradient_direction_str = 'increasing';
            else
                edges_buf(n_edges).gradient_direction_str = 'decreasing';
            end
            edges_buf(n_edges).paired_status_str      = 'single';
            edges_buf(n_edges).paired_with_idx        = NaN;
            edges_buf(n_edges).weight                 = 1.0;

            used_peak_mask(best_idx) = true;
        end

        % ------------------------------------------------------------
        % 2b. Paired edges: E5, E6
        % ------------------------------------------------------------
        R5 = R_nominal_pix(paired_idx(1));
        R6 = R_nominal_pix(paired_idx(2));

        % 联合搜索范围: [R5 - hw, R6 + hw]
        pair_lo = R5 - hw_pix;
        pair_hi = R6 + hw_pix;

        pair_mask = (peak_r_arr >= pair_lo) & (peak_r_arr <= pair_hi) ...
                  & ~used_peak_mask;

        pair_cand_r    = peak_r_arr(pair_mask);
        pair_cand_val  = peak_val_arr(pair_mask);
        pair_cand_sign = peak_sign_arr(pair_mask);

        % Case C: 0 峰 → 两边缘 missing, 不加入 edges
        if isempty(pair_cand_r)
            continue;
        end

        % Case B 子情形之一: 仅 1 峰 → paired_unresolved, 不加入 edges
        if numel(pair_cand_r) == 1
            continue;
        end

        % 对候选按 r 升序排序
        [pair_cand_r, sort_idx] = sort(pair_cand_r);
        pair_cand_val  = pair_cand_val(sort_idx);
        pair_cand_sign = pair_cand_sign(sort_idx);

        % 寻找符合条件的 (inner: -1, outer: +1) 对, 距离 ∈ [min_gap, max_gap].
        % 在所有相邻和近邻对中, 找最强 (两峰 |val| 之和最大) 的合法配对.
        % 这里采用 O(n_p^2) 双循环, 因 n_p 通常 <= 4 (E5/E6 联合窗内峰数极少),
        % 计算开销可忽略, 且实现直接, 避免引入额外排序假设带来的边界 bug.
        n_p = numel(pair_cand_r);
        best_pair_inner = 0;
        best_pair_outer = 0;
        best_pair_strength = -inf;

        for i = 1:n_p-1
            for j = i+1:n_p
                gap = pair_cand_r(j) - pair_cand_r(i);
                if gap < paired_min_gap_pix || gap > paired_max_gap_pix
                    continue;
                end
                if pair_cand_sign(i) ~= -1 || pair_cand_sign(j) ~= +1
                    continue;
                end
                strength = abs(pair_cand_val(i)) + abs(pair_cand_val(j));
                if strength > best_pair_strength
                    best_pair_strength = strength;
                    best_pair_inner = i;
                    best_pair_outer = j;
                end
            end
        end

        if best_pair_inner == 0
            % Case B / D: 多峰但无合法配对 → paired_unresolved
            continue;
        end

        % Case A: paired_resolved
        % 内峰 → E5, 外峰 → E6
        r_inner_raw = pair_cand_r(best_pair_inner);
        r_outer_raw = pair_cand_r(best_pair_outer);

        r_inner_ref = parabolic_refine(r_grad, grad_profile, r_inner_raw, -1);
        r_outer_ref = parabolic_refine(r_grad, grad_profile, r_outer_raw, +1);

        u_inner = u_c_init + r_inner_ref * cos_th;
        v_inner = v_c_init + r_inner_ref * sin_th;
        u_outer = u_c_init + r_outer_ref * cos_th;
        v_outer = v_c_init + r_outer_ref * sin_th;

        % 内点 (E5)
        n_edges = n_edges + 1;
        edges_buf(n_edges).u_pix                  = u_inner;
        edges_buf(n_edges).v_pix                  = v_inner;
        edges_buf(n_edges).R_assigned_pix         = R5;
        edges_buf(n_edges).edge_idx               = paired_idx(1);
        edges_buf(n_edges).angle_rad              = th;
        edges_buf(n_edges).edge_strength          = abs(pair_cand_val(best_pair_inner));
        edges_buf(n_edges).gradient_direction_str = 'decreasing';
        edges_buf(n_edges).paired_status_str      = 'paired_resolved';
        edges_buf(n_edges).paired_with_idx        = paired_idx(2);
        edges_buf(n_edges).weight                 = paired_w;

        % 外点 (E6)
        n_edges = n_edges + 1;
        edges_buf(n_edges).u_pix                  = u_outer;
        edges_buf(n_edges).v_pix                  = v_outer;
        edges_buf(n_edges).R_assigned_pix         = R6;
        edges_buf(n_edges).edge_idx               = paired_idx(2);
        edges_buf(n_edges).angle_rad              = th;
        edges_buf(n_edges).edge_strength          = abs(pair_cand_val(best_pair_outer));
        edges_buf(n_edges).gradient_direction_str = 'increasing';
        edges_buf(n_edges).paired_status_str      = 'paired_resolved';
        edges_buf(n_edges).paired_with_idx        = paired_idx(1);
        edges_buf(n_edges).weight                 = paired_w;
    end

    % ------------------------------------------------------------
    % 3. 截断输出
    % ------------------------------------------------------------
    if n_edges == 0
        % 空 struct array, 保持 schema
        edges = edges_template([]);
    else
        edges = edges_buf(1:n_edges);
    end
end


% ============================================================
%  内部辅助函数
% ============================================================

function [peak_r, peak_val, peak_sign] = local_find_extrema(r_grad, grad_profile, min_abs_val)
% 局部极值检测 (避免 Signal Processing Toolbox).
% 返回所有 |grad| > min_abs_val 的 strict local extrema (峰或谷).
% peak_sign = +1 (峰, 局部最大), -1 (谷, 局部最小).
%
% 输入:
%   r_grad         [n x 1] 梯度位置
%   grad_profile   [n x 1] 梯度值 (可能含 NaN)
%   min_abs_val    阈值
%
% 输出:
%   peak_r    [m x 1] 极值位置
%   peak_val  [m x 1] 极值梯度值 (带符号)
%   peak_sign [m x 1] +1 (max) / -1 (min)

    n = numel(grad_profile);
    if n < 3
        peak_r = []; peak_val = []; peak_sign = [];
        return;
    end

    % 比较内部点与邻居
    g = grad_profile(:);
    is_max = false(n, 1);
    is_min = false(n, 1);

    for i = 2:n-1
        gi  = g(i);
        gm1 = g(i-1);
        gp1 = g(i+1);
        if isnan(gi) || isnan(gm1) || isnan(gp1)
            continue;
        end
        % strict max
        if gi > gm1 && gi > gp1 && gi > min_abs_val
            is_max(i) = true;
        end
        % strict min
        if gi < gm1 && gi < gp1 && gi < -min_abs_val
            is_min(i) = true;
        end
    end

    idx_max = find(is_max);
    idx_min = find(is_min);
    all_idx = [idx_max; idx_min];

    peak_r    = r_grad(all_idx);
    peak_val  = g(all_idx);
    peak_sign = [ones(numel(idx_max), 1); -ones(numel(idx_min), 1)];

    % 按 r 排序
    [peak_r, sort_i] = sort(peak_r);
    peak_val  = peak_val(sort_i);
    peak_sign = peak_sign(sort_i);
end


function r_refined = parabolic_refine(r_grad, grad_profile, r_peak, sgn)
% 在离散梯度 profile 上对位于 r_peak 附近的极值进行三点抛物线精化.
%
% sgn = +1: 极大值; sgn = -1: 极小值. 直接以 grad_profile 值代入抛物线公式
% (对极大和极小都成立), 返回精化后的 r.

    % 找最接近 r_peak 的离散索引
    [~, i_center] = min(abs(r_grad - r_peak));

    if i_center <= 1 || i_center >= numel(r_grad)
        r_refined = r_grad(i_center);
        return;
    end

    y_m1 = grad_profile(i_center - 1);
    y_0  = grad_profile(i_center);
    y_p1 = grad_profile(i_center + 1);

    if any(isnan([y_m1, y_0, y_p1]))
        r_refined = r_grad(i_center);
        return;
    end

    denom = y_m1 - 2 * y_0 + y_p1;
    if abs(denom) < eps('double')
        r_refined = r_grad(i_center);
        return;
    end

    delta = 0.5 * (y_m1 - y_p1) / denom;

    % 拘束 δ ∈ [-1, 1], 防退化样本误判
    if delta > 1, delta = 1; end
    if delta < -1, delta = -1; end

    % 估计步长 (r_grad 应为等步长)
    if i_center < numel(r_grad)
        step = r_grad(i_center + 1) - r_grad(i_center);
    else
        step = r_grad(i_center) - r_grad(i_center - 1);
    end

    r_refined = r_grad(i_center) + delta * step;

    % 不限制 sgn 检查: 调用方已保证 sgn 与峰类型一致.
    % 但为防止极少数 NaN 邻居导致荒谬结果, 加 r 范围保护:
    if ~isfinite(r_refined)
        r_refined = r_grad(i_center);
    end
end
