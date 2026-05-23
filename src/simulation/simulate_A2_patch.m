function patch = simulate_A2_patch(params, cfg)
% simulate_A2_patch - 生成带噪 12-bit 局部 A2 同心圆图像 (v0.1.1 历史接口)
%
% 当前实现为 simulate_feature_patch 的薄包装. 仿真流水线 (超采样画布渲染 →
% PSF 卷积 → 10×10 下采样 → 背景+噪声+12-bit 量化) 已抽象至通用入口;
% 几何由 build_feature_spec('A2', cfg) 给出. 输出 schema 与原版 bit-exact 兼容.
%
% 输入 params (struct):
%   .u_true_pix              double, 真中心 u (子像素, 局部 1-based 坐标)
%   .v_true_pix              double, 真中心 v
%   .z_defocus_mm            double, 离焦量, 0 = 在焦
%   .bg_DN                   double, 平均背景 DN
%   .bg_tilt_u_DN_per_pix    double
%   .bg_tilt_v_DN_per_pix    double
%   .sigma_noise_DN          double
%   .window_size_pix         double (可选, 默认 cfg.sim_default_window_pix)
%   .seed                    uint32
%
% 输出 patch (struct):
%   .I_DN                     uint16 [N x N], 12-bit 仿真图 (0-4095)
%   .u_true_pix               double
%   .v_true_pix               double
%   .params_snapshot          struct
%   .window_size_pix          double
%   .window_origin_u_pix      double
%   .window_origin_v_pix      double
%   .psf_sigma_used_pix       double
%   .feature_spec_snapshot    struct (新增, 历史调用方可忽略)

    feature_spec = build_feature_spec('A2', cfg);
    patch = simulate_feature_patch(feature_spec, params, cfg);
end
