function [u_ncc_pix, v_ncc_pix, info] = ncc_initial_center( ...
        image_patch, template_patch, u_init_pix, v_init_pix, ...
        u_template_center_pix, v_template_center_pix, opts)
% ncc_initial_center  (Task 2) 用 normalized cross-correlation 找质心粗位置
%
% 用法:
%   [u, v, info] = ncc_initial_center(I_DN, T, u_init, v_init, u_tc, v_tc);
%   [u, v, info] = ncc_initial_center(..., struct('search_radius_pix', 30));
%
% 输入:
%   image_patch                [Ni × Ni] 观测图 (uint16/double); 内部转 double
%                              并减去局部均值, 因此 DN 偏置不影响 NCC
%   template_patch             [Nt × Nt] 模板, 由 render_template_patch 给出,
%                              暗特征值为 1, 背景 0
%   u_init_pix, v_init_pix     中心粗初值 (子像素, 1-based; 通常 = patch 几何中心)
%   u_template_center_pix      模板的中心点 (子像素, 1-based); 必须 ≤ Nt
%   v_template_center_pix
%   opts                       (可选) struct:
%                                .search_radius_pix  在 init 附近搜索半径 (pix, 默认 30)
%                                .subpixel           true (默认) → 2D 抛物线峰拟合
%                                .invert_image       false (默认) → 假定 image_patch
%                                                    是 "亮背景 + 暗特征" (与 fit 输入一致),
%                                                    内部自动取负使其与 template 同号
%
% 输出:
%   u_ncc_pix     标量, NCC 找到的中心 u (pix, 1-based, 在 image_patch 坐标系)
%   v_ncc_pix     同
%   info          struct:
%                   .ncc_peak           NCC 峰值 (∈ [-1, 1]); 越大越自信
%                   .ncc_peak_ratio     峰值 / 第二大局部值; > 2 为典型 "明显单峰"
%                   .integer_offset_u   整数像素阶段的偏移 (相对 init)
%                   .integer_offset_v
%                   .subpixel_dx        2D 抛物线 sub-pix 偏移 (相对整数峰)
%                   .subpixel_dy
%                   .search_radius_pix
%                   .ok                 logical, false 时 (u,v) 退回 init
%                   .fail_reason
%
% 实现:
%   1. image 减去局部均值 + invert (使暗特征变正值, 与 template 同号);
%   2. normxcorr2(template, image) 得到 (Ni+Nt-1) × (Ni+Nt-1) 相关图;
%   3. 在 init ± search_radius 限定区域内找整数峰;
%   4. 在整数峰周围 3×3 邻域用 2D 抛物线插值得到 sub-pix 偏移;
%   5. 把整数峰位置 + sub-pix offset 换算回 image_patch 的中心 (u, v).
%
% 注意:
%   - 失败时 (峰过低 / 在边界), 返回 init + ok=false, 不报错.
%   - 仅作 Task 3 fit_template_center 的初值; 不应作硬 fail 条件.
%   - 依赖 Image Processing Toolbox 的 normxcorr2 (项目已要求).

if nargin < 7 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'search_radius_pix'), opts.search_radius_pix = 30;    end
if ~isfield(opts, 'subpixel'),          opts.subpixel          = true;  end
if ~isfield(opts, 'invert_image'),      opts.invert_image      = true;  end

% --- 缺省返回值 ---
u_ncc_pix = u_init_pix;
v_ncc_pix = v_init_pix;
info = struct( ...
    'ncc_peak',          NaN, ...
    'ncc_peak_ratio',    NaN, ...
    'integer_offset_u',  0, ...
    'integer_offset_v',  0, ...
    'subpixel_dx',       0, ...
    'subpixel_dy',       0, ...
    'search_radius_pix', opts.search_radius_pix, ...
    'ok',                false, ...
    'fail_reason',       'init');

% --- 输入校验 ---
[Ni_v, Ni_u] = size(image_patch);
[Nt_v, Nt_u] = size(template_patch);
if Nt_u > Ni_u || Nt_v > Ni_v
    info.fail_reason = 'template_larger_than_image';
    return;
end
if ~isfinite(u_init_pix) || ~isfinite(v_init_pix)
    info.fail_reason = 'non_finite_init';
    return;
end

% --- 1. image 预处理: 减均值 + 取反 (暗→亮, 与 template 同号) ---
img = double(image_patch);
img = img - mean(img(:));
if opts.invert_image
    img = -img;
end

% --- 2. normxcorr2 ---
% normxcorr2(T, I) 输出尺寸 (Ni+Nt-1, Ni+Nt-1).
% 输出 (k, l) 对应 template 左上角对齐到 image 的 (k - Nt + 1, l - Nt + 1).
% 等价: 整张 template 中心 (u_tc, v_tc) 落在 image 的 (k - Nt + v_tc, l - Nt + u_tc).
try
    C = normxcorr2(template_patch, img);
catch ME
    info.fail_reason = sprintf('normxcorr2_failed:%s', ME.identifier);
    return;
end

% --- 3. 在 init 周围 search_radius 限定整数峰 ---
% 把搜索范围转换到 C 的索引空间.
% image 上坐标 (u_target, v_target) 对应 C 上 (k, l) = (v_target + Nt_v - v_tc,
%                                                       u_target + Nt_u - u_tc)
% 但这两个值是连续的; 整数索引为 round 后.
u_lo = max(1, round(u_init_pix - opts.search_radius_pix));
u_hi = min(Ni_u, round(u_init_pix + opts.search_radius_pix));
v_lo = max(1, round(v_init_pix - opts.search_radius_pix));
v_hi = min(Ni_v, round(v_init_pix + opts.search_radius_pix));

k_lo = v_lo + Nt_v - round(v_template_center_pix);
k_hi = v_hi + Nt_v - round(v_template_center_pix);
l_lo = u_lo + Nt_u - round(u_template_center_pix);
l_hi = u_hi + Nt_u - round(u_template_center_pix);

% 边界保护
k_lo = max(2, k_lo); k_hi = min(size(C, 1) - 1, k_hi);  % 留 1 给 subpix 邻域
l_lo = max(2, l_lo); l_hi = min(size(C, 2) - 1, l_hi);

if k_lo >= k_hi || l_lo >= l_hi
    info.fail_reason = 'search_window_empty';
    return;
end

C_sub = C(k_lo:k_hi, l_lo:l_hi);

% --- 找峰 ---
[peak_val, idx] = max(C_sub(:));
[ki, li] = ind2sub(size(C_sub), idx);
k_peak = ki + k_lo - 1;
l_peak = li + l_lo - 1;

info.ncc_peak = peak_val;

% 峰比 (相对 sub 区域中位数, 简单稳健的"明显度"度量)
sec_val = median(C_sub(:));
if sec_val > 0
    info.ncc_peak_ratio = peak_val / sec_val;
else
    info.ncc_peak_ratio = NaN;
end

% --- 4. 2D 抛物线 sub-pix 峰 ---
dx = 0; dy = 0;
if opts.subpixel && k_peak > 1 && k_peak < size(C, 1) ...
        && l_peak > 1 && l_peak < size(C, 2)
    % v 方向 (行)
    Cm = C(k_peak - 1, l_peak);
    Cp = C(k_peak + 1, l_peak);
    C0 = C(k_peak,     l_peak);
    denom_v = Cm - 2 * C0 + Cp;
    if abs(denom_v) > eps
        dy = 0.5 * (Cm - Cp) / denom_v;
        if abs(dy) > 1, dy = 0; end  % 抛物线外推不可信
    end
    % u 方向 (列)
    Cm = C(k_peak, l_peak - 1);
    Cp = C(k_peak, l_peak + 1);
    denom_u = Cm - 2 * C0 + Cp;
    if abs(denom_u) > eps
        dx = 0.5 * (Cm - Cp) / denom_u;
        if abs(dx) > 1, dx = 0; end
    end
end

% --- 5. 换算回 image 坐标 ---
% image 上中心 (u_target, v_target) ↔ C 上整数 (k_peak, l_peak):
%   v_target = k_peak - Nt_v + v_tc
%   u_target = l_peak - Nt_u + u_tc
% sub-pix dx, dy 在 C 坐标系下加到 (k_peak, l_peak)
u_ncc_pix = (l_peak + dx) - Nt_u + u_template_center_pix;
v_ncc_pix = (k_peak + dy) - Nt_v + v_template_center_pix;

info.integer_offset_u = (l_peak - Nt_u + u_template_center_pix) - u_init_pix;
info.integer_offset_v = (k_peak - Nt_v + v_template_center_pix) - v_init_pix;
info.subpixel_dx = dx;
info.subpixel_dy = dy;
info.ok = true;
info.fail_reason = 'ok';

end
