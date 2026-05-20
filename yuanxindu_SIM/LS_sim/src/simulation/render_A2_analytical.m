function I_norm = render_A2_analytical(N_canvas, u_c_canvas, v_c_canvas, cfg)
% render_A2_analytical - 在超采样画布上解析渲染 A2 同心圆几何
%
% 输出归一化亮度图, 1.0 = 透光 (亮), 0.0 = 遮光 (暗).
% 矢量化实现, 不用 for 循环.
%
% A2 几何 (PROJECT_BACKGROUND.md 第 2 章):
%   半径 R (μm):    15.6   31.3   62.5   70.3   117.2   121.1   250
%   边缘编号:        E1     E2     E3     E4     E5      E6      E7
%   r < R1:            黑 (中心遮光)
%   R1 < r < R2:       白 (透光环带 1)
%   R2 < r < R3:       黑
%   R3 < r < R4:       白 (透光环带 2)
%   R4 < r < R5:       黑
%   R5 < r < R6:       白 (透光环带 3, E5/E6 间距仅 1.56 pix 为关键风险点)
%   R6 < r < R7:       黑
%   r > R7:            白 (背景透光)
%
% 输入:
%   N_canvas      double, 画布尺寸 (sub-pix), 通常 = N_pix × cfg.sim_oversample
%   u_c_canvas    double, A2 中心在画布上的 u (列) 坐标
%   v_c_canvas    double, A2 中心在画布上的 v (行) 坐标
%   cfg           struct, 见 cfg_default.m. 需要字段:
%                   .A2_R_um (1x7 半径数组)
%                   .sim_sub_pix_um (sub-pixel 物理尺寸 μm)
%
% 输出:
%   I_norm        [N_canvas x N_canvas] double, 归一化亮度图 ∈ {0, 1}

    R_um = cfg.A2_R_um;   % [R1...R7]

    % meshgrid: J = 列索引 = u (X 方向), I = 行索引 = v (Y 方向)
    [J, I] = meshgrid(1:N_canvas, 1:N_canvas);

    % 每个 sub-pixel 到中心的物方距离 (μm)
    r_um = sqrt((J - u_c_canvas).^2 + (I - v_c_canvas).^2) * cfg.sim_sub_pix_um;

    % 按 A2 7 环带几何决定亮暗 (矢量化)
    I_norm = zeros(size(r_um));
    I_norm(r_um < R_um(1))                   = 0;   % 中心遮光
    I_norm(r_um >= R_um(1) & r_um < R_um(2)) = 1;   % 环带 1 (透光)
    I_norm(r_um >= R_um(2) & r_um < R_um(3)) = 0;   % 遮光
    I_norm(r_um >= R_um(3) & r_um < R_um(4)) = 1;   % 环带 2 (透光)
    I_norm(r_um >= R_um(4) & r_um < R_um(5)) = 0;   % 遮光
    I_norm(r_um >= R_um(5) & r_um < R_um(6)) = 1;   % 环带 3 (透光, 仅 3.9 μm 宽)
    I_norm(r_um >= R_um(6) & r_um < R_um(7)) = 0;   % 遮光 (R7 内最外圈)
    I_norm(r_um >= R_um(7))                  = 1;   % 背景透光
end
