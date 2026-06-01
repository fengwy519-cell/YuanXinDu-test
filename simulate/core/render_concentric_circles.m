function I_norm = render_concentric_circles(N_canvas, u_c_canvas, v_c_canvas, R_um_arr, cfg)
% render_concentric_circles - 通用 7 环同心圆解析渲染 (A1/A2/A3/A4 共享)
%
% A1..A4 仅半径数值不同, 7 环拓扑完全一致 (由小到大: dark, bright, dark,
% bright, dark, bright, dark, 背景白). 本函数把 render_A2_analytical 的
% A2 专用版本参数化, R_um_arr 由调用方传入.
%
% 输入:
%   N_canvas      double, 画布尺寸 (sub-pix)
%   u_c_canvas    double, 中心 u (1-based 画布坐标)
%   v_c_canvas    double, 中心 v
%   R_um_arr      [1 x N_edges] 半径数组 (μm), 单调递增
%                 v0.1: 仅支持 N_edges = 7 的 A 类几何
%   cfg           struct, 用到 .sim_sub_pix_um
%
% 输出:
%   I_norm        [N_canvas x N_canvas] double ∈ {0, 1},
%                 1.0 = 透光 (亮), 0.0 = 遮光 (暗)
%
% 与 render_A2_analytical 几何一致, 边界判据完全相同.

    assert(numel(R_um_arr) == 7, ...
        'render_concentric_circles: v0.1 仅支持 7 边几何');
    R = R_um_arr(:).';   % 行向量

    [J, I] = meshgrid(1:N_canvas, 1:N_canvas);
    r_um = sqrt((J - u_c_canvas).^2 + (I - v_c_canvas).^2) * cfg.sim_sub_pix_um;

    I_norm = zeros(size(r_um));
    I_norm(r_um < R(1))                = 0;   % 中心遮光
    I_norm(r_um >= R(1) & r_um < R(2)) = 1;   % 环带 1
    I_norm(r_um >= R(2) & r_um < R(3)) = 0;
    I_norm(r_um >= R(3) & r_um < R(4)) = 1;   % 环带 2
    I_norm(r_um >= R(4) & r_um < R(5)) = 0;
    I_norm(r_um >= R(5) & r_um < R(6)) = 1;   % 环带 3 (E5/E6 paired)
    I_norm(r_um >= R(6) & r_um < R(7)) = 0;
    I_norm(r_um >= R(7))               = 1;   % 背景透光
end
