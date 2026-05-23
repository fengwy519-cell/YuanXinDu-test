function I_norm = render_crosshair(N_canvas, u_c_canvas, v_c_canvas, ...
                                   length_um, linewidth_um, gap_um, cfg)
% render_crosshair - B 类十字线解析渲染 (单线 / 双线)
%
% LBTEK RTS3Ee-P B1..B5 十字线图案. 正测试靶 (铬膜正): 图案 = 暗 (chrome),
% 背景 = 亮 (透光). 输出归一化亮度图.
%
% 几何:
%   gap_um == 0  : 单线十字 (B3). 一条水平条 + 一条垂直条, 中心交叉.
%                  两条都长 length_um, 宽 linewidth_um.
%   gap_um  > 0  : 双线十字 (B1/B2/B4/B5). 水平臂 = 两条平行水平条 (沿 u 长 length_um,
%                  沿 v 厚 linewidth_um), 两条中心线分别在 v_c ± (linewidth_um+gap_um)/2;
%                  垂直臂同构, 镜像到 u 方向.
%                  "线间空隙" (两条暗条之间的亮区宽度) = gap_um.
%
% 输入:
%   N_canvas        double, 画布尺寸 (sub-pix)
%   u_c_canvas      double, 十字中心 u (1-based)
%   v_c_canvas      double, 十字中心 v
%   length_um       double, 十字臂全长 (μm), 通常 500
%   linewidth_um    double, 单条线宽 (μm)
%   gap_um          double, 双线空隙宽度 (μm); 0 表示单线
%   cfg             struct, 用到 .sim_sub_pix_um
%
% 输出:
%   I_norm          [N_canvas x N_canvas] double ∈ {0, 1}, 1=亮 (背景), 0=暗 (图案)

    assert(length_um > 0 && linewidth_um > 0 && gap_um >= 0, ...
        'render_crosshair: length/linewidth must be positive, gap nonneg');

    [J, I] = meshgrid(1:N_canvas, 1:N_canvas);
    du_um = (J - u_c_canvas) * cfg.sim_sub_pix_um;
    dv_um = (I - v_c_canvas) * cfg.sim_sub_pix_um;

    half_len_um = length_um / 2;
    half_lw_um  = linewidth_um / 2;

    if gap_um == 0
        % 单线十字 (B3)
        is_horiz_bar = (abs(dv_um) <= half_lw_um) & (abs(du_um) <= half_len_um);
        is_vert_bar  = (abs(du_um) <= half_lw_um) & (abs(dv_um) <= half_len_um);
        is_dark = is_horiz_bar | is_vert_bar;
    else
        % 双线十字 (B1/B2/B4/B5)
        % 每条暗线的"中心线"到十字中心距离 = (linewidth + gap) / 2
        bar_offset_um = (linewidth_um + gap_um) / 2;

        % 水平臂: 两条平行水平条, 中心在 v_c ± bar_offset_um
        in_h1 = (abs(dv_um - bar_offset_um) <= half_lw_um) ...
              & (abs(du_um) <= half_len_um);
        in_h2 = (abs(dv_um + bar_offset_um) <= half_lw_um) ...
              & (abs(du_um) <= half_len_um);

        % 垂直臂: 两条平行垂直条, 中心在 u_c ± bar_offset_um
        in_v1 = (abs(du_um - bar_offset_um) <= half_lw_um) ...
              & (abs(dv_um) <= half_len_um);
        in_v2 = (abs(du_um + bar_offset_um) <= half_lw_um) ...
              & (abs(dv_um) <= half_len_um);

        is_dark = in_h1 | in_h2 | in_v1 | in_v2;
    end

    I_norm = ones(size(is_dark));
    I_norm(is_dark) = 0;
end
