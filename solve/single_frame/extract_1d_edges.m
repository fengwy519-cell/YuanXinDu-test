function edges = extract_1d_edges(profile_DN, min_grad_DN, smooth_radius)
% extract_1d_edges  在 1-D profile 上检测 sub-pixel 边缘位置 (升沿/降沿)
%
% 用于 B 类十字线投影的边缘对检测. 算法:
%   1. (可选) 三点 box 平滑
%   2. 计算前差梯度 g(i) = profile(i+1) - profile(i), 位置 = i + 0.5
%   3. 局部极值检测: |g| > min_grad_DN, 且严格大于左右邻居
%   4. 抛物线三点精化 (sub-grid 精度)
%
% 输入:
%   profile_DN     [N x 1] double, 1-D 信号 (背景已扣除后, 暗特征 → 正峰)
%                  通常 = sum_over_orthogonal(B - I).
%                  本函数对单调极性无要求 (峰/谷都返回).
%   min_grad_DN    double, 梯度绝对值阈值 (DN per index)
%   smooth_radius  double (可选), 平滑半窗口, 0 = 不平滑 (默认)
%
% 输出 edges  struct array, 每个元素:
%   .x_sub        double, 边缘位置 (sub-grid index, 1-based, 边缘在 i 和 i+1 之间时 ~ i+0.5)
%   .grad_val     double, 极值梯度值 (带符号)
%   .sign         +1 (rising, profile 递增) | -1 (falling, profile 递减)

    if nargin < 3 || isempty(smooth_radius)
        smooth_radius = 0;
    end

    profile_DN = profile_DN(:);
    N = numel(profile_DN);

    edges = repmat(struct('x_sub', NaN, 'grad_val', NaN, 'sign', 0), 0, 1);
    if N < 4
        return;
    end

    % (1) 平滑
    if smooth_radius > 0
        kern = ones(2*smooth_radius + 1, 1) / (2*smooth_radius + 1);
        profile_s = conv(profile_DN, kern, 'same');
    else
        profile_s = profile_DN;
    end

    % (2) 前差梯度: g(i) = profile_s(i+1) - profile_s(i), 位置在 i + 0.5
    g = diff(profile_s);
    n_g = numel(g);

    % (3) 局部极值
    for i = 2:n_g-1
        gi  = g(i);
        gm1 = g(i-1);
        gp1 = g(i+1);
        if abs(gi) <= min_grad_DN
            continue;
        end
        if gi > 0
            % rising 极大
            if gi > gm1 && gi > gp1
                x_ref = parabolic_refine_1d(g, i);
                edges(end+1, 1) = struct('x_sub', x_ref + 0.5, ...
                                         'grad_val', gi, 'sign', +1); %#ok<AGROW>
            end
        else
            % falling 极小
            if gi < gm1 && gi < gp1
                x_ref = parabolic_refine_1d(g, i);
                edges(end+1, 1) = struct('x_sub', x_ref + 0.5, ...
                                         'grad_val', gi, 'sign', -1); %#ok<AGROW>
            end
        end
    end
end


function x_ref = parabolic_refine_1d(g, i)
% 三点抛物线精化: y(i-1), y(i), y(i+1) → 极值位置. 返回 sub-grid 的 i + δ.
    y_m1 = g(i-1);
    y_0  = g(i);
    y_p1 = g(i+1);
    denom = y_m1 - 2 * y_0 + y_p1;
    if abs(denom) < eps('double')
        x_ref = i;
        return;
    end
    delta = 0.5 * (y_m1 - y_p1) / denom;
    if delta > 1,  delta = 1;  end
    if delta < -1, delta = -1; end
    x_ref = i + delta;
end
