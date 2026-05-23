function I_norm = render_A2_analytical(N_canvas, u_c_canvas, v_c_canvas, cfg)
% render_A2_analytical - A2 同心圆解析渲染 (v0.1.1 历史接口)
%
% 当前实现为通用 render_concentric_circles 的薄包装, 接口与输出 bit-exact
% 兼容. 几何细节与 R 数组见 render_concentric_circles.m.
%
% 输入:
%   N_canvas      double, 画布尺寸 (sub-pix)
%   u_c_canvas    double, A2 中心 u (1-based)
%   v_c_canvas    double, A2 中心 v
%   cfg           struct, 用到 .A2_R_um 与 .sim_sub_pix_um
%
% 输出:
%   I_norm        [N_canvas x N_canvas] double ∈ {0, 1}

    I_norm = render_concentric_circles(N_canvas, u_c_canvas, v_c_canvas, ...
                                       cfg.A2_R_um, cfg);
end
