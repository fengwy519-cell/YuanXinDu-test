function mask = render_ideal_pattern_mask(feature_spec, N_pix, ...
                                          u_c_pix, v_c_pix, cfg, opts)
% render_ideal_pattern_mask  (Task 2) 渲染理想暗特征 mask, 不含 PSF / 噪声
%
% 用法:
%   mask = render_ideal_pattern_mask(feature_spec, N_pix, u_c, v_c, cfg);
%   mask = render_ideal_pattern_mask(..., struct('aa_factor', 4));
%
% 输入:
%   feature_spec   struct, 来自 build_feature_spec (type='concentric' | 'crosshair')
%   N_pix          标量, 输出 mask 尺寸 (pix)
%   u_c_pix        中心 u (子像素, 1-based)
%   v_c_pix        中心 v
%   cfg            struct, 用到 cfg.M_dimless, cfg.p_um_per_pix,
%                                cfg.A2_n_edges (concentric), cfg.B_length_um
%   opts           (可选) struct:
%                    .aa_factor   anti-aliasing 超采样倍率 (默认 4)
%                                 与仿真器的 10× 不同, 避免 inverse-crime 紧耦合
%
% 输出:
%   mask           [N_pix × N_pix] double ∈ [0, 1]
%                  1 = 暗特征核心 (墨块/线条中心)
%                  0 = 亮背景
%                  中间值 = anti-aliased 边缘部分像素覆盖率
%
% 设计要点:
%   1. 与 render_feature_canvas (仿真侧) **独立**: 不复用其代码;
%      用 aa_factor=4 而非 10, 强制走不同的离散化路径.
%   2. mask 表达"暗特征 dark feature" (与 fit 模板拟合内 D_j 一致), 即
%      ideal patch intensity = bg - amplitude * mask.
%   3. anti-aliasing: 每个 pix 内 aa_factor×aa_factor 子网格点, 计算落在
%      暗区的比例.
%
% 注意:
%   PSF 卷积不在此处, 由 apply_psf_to_template 完成.

if nargin < 6 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'aa_factor'), opts.aa_factor = 4; end

assert(isscalar(N_pix) && N_pix > 0 && mod(N_pix, 1) == 0, ...
    'render_ideal_pattern_mask: N_pix must be positive integer');

aa = opts.aa_factor;
assert(isscalar(aa) && aa >= 1 && mod(aa, 1) == 0, ...
    'render_ideal_pattern_mask: opts.aa_factor must be positive integer');

% --- 构造子像素网格 ---
% 每个 pix (i, j) 中心在 (i, j) (1-based); subgrid 偏移 ∈ {-0.5+0.5/aa, ..., +0.5-0.5/aa}
sub_off = ((1:aa) - 0.5) / aa - 0.5;       % 长度 aa, 范围 (-0.5, +0.5)
[GU, GV] = meshgrid(1:N_pix, 1:N_pix);     % pix 中心整数坐标
[SU, SV] = meshgrid(sub_off, sub_off);     % aa x aa 子像素偏移

% 累积 N_pix × N_pix 的 "落入暗区" 计数
hit_count = zeros(N_pix, N_pix);

% 像素到物理坐标 (um) 的换算 (与仿真器一致, 但路径独立)
M_abs = abs(cfg.M_dimless);
p     = cfg.p_um_per_pix;

% --- 子循环: 对每个子像素偏移, 整张图判 dark/bright ---
for kk = 1:aa
    for ll = 1:aa
        % 当前所有 pix 的子采样点坐标 (pix)
        UU = GU + SU(kk, ll);
        VV = GV + SV(kk, ll);
        % 相对中心的位移 (pix)
        du = UU - u_c_pix;
        dv = VV - v_c_pix;
        % 物理位移 (um, 对应 object plane)
        du_um = du * p / M_abs;
        dv_um = dv * p / M_abs;

        switch feature_spec.type
            case 'concentric'
                hit = dark_concentric(du_um, dv_um, feature_spec.R_um_arr);
            case 'crosshair'
                hit = dark_crosshair(du_um, dv_um, feature_spec, cfg);
            otherwise
                error('render_ideal_pattern_mask:bad_type', ...
                    'unknown feature_spec.type: %s', feature_spec.type);
        end
        hit_count = hit_count + double(hit);
    end
end

mask = hit_count / (aa * aa);

end


% ==========================================================
function hit = dark_concentric(du_um, dv_um, R_um_arr)
% 同心圆 7 环暗区判定 (与 render_concentric_circles 一致):
%   暗: r < R(1)  或  R(2)<=r<R(3)  或  R(4)<=r<R(5)  或  R(6)<=r<R(7)
%   亮: 其他
R = R_um_arr;
r = sqrt(du_um.^2 + dv_um.^2);
hit = (r < R(1)) | ...
      (r >= R(2) & r < R(3)) | ...
      (r >= R(4) & r < R(5)) | ...
      (r >= R(6) & r < R(7));
end


% ==========================================================
function hit = dark_crosshair(du_um, dv_um, spec, cfg) %#ok<INUSD>
% 十字线暗区判定:
%   单线: 两条相互垂直的暗线, 线宽 linewidth_um, 全长 length_um
%   双线: 每个方向上两条线 (中心对称), 间距 = linewidth + gap
half_len = spec.length_um / 2;
half_lw  = spec.linewidth_um / 2;

% u 方向 (水平线: 长度沿 u, 宽度沿 v)
u_in_len  = abs(du_um) <= half_len;
v_in_line = abs(dv_um) <= half_lw;

% v 方向 (垂直线: 长度沿 v, 宽度沿 u)
v_in_len  = abs(dv_um) <= half_len;
u_in_line = abs(du_um) <= half_lw;

if spec.is_double && spec.gap_um > 0
    % 双线: 两条平行线, 中心间距 = linewidth + gap
    half_pair = (spec.linewidth_um + spec.gap_um) / 2;
    % 水平: dv 距离 ±half_pair 内, 宽度 half_lw
    v_in_pair = abs(abs(dv_um) - half_pair) <= half_lw;
    horiz = u_in_len & v_in_pair;
    % 垂直: du 距离 ±half_pair 内
    u_in_pair = abs(abs(du_um) - half_pair) <= half_lw;
    vert  = v_in_len & u_in_pair;
else
    horiz = u_in_len & v_in_line;
    vert  = v_in_len & u_in_line;
end

hit = horiz | vert;
end
