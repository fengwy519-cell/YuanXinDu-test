function result = fit_A2_center(I_DN, u_init_pix, v_init_pix, cfg, z_mm)
% fit_A2_center  从 12-bit 局部 A2 图像反推同心圆中心和不确定度 (v0.1.1 历史接口).
%
%   result = fit_A2_center(I_DN, u_init_pix, v_init_pix, cfg)
%   result = fit_A2_center(I_DN, u_init_pix, v_init_pix, cfg, z_mm)
%
% 当前实现为 fit_concentric_center 的薄包装, R_um 固定为 cfg.A2_R_um.
% 接口契约 / 输出字段 / Tier-2 R7-only 兜底 / QC 行为均与原版 bit-exact 一致.
%
% 通用 A1/A3/A4 拟合请直接调用 fit_concentric_center(I_DN, u, v, cfg.Ai_R_um, cfg, z).

    if nargin < 5
        result = fit_concentric_center(I_DN, u_init_pix, v_init_pix, ...
                                       cfg.A2_R_um, cfg);
    else
        result = fit_concentric_center(I_DN, u_init_pix, v_init_pix, ...
                                       cfg.A2_R_um, cfg, z_mm);
    end
end
