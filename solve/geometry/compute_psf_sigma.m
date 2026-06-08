function [sigma_psf_sub_pix, info] = compute_psf_sigma(z_defocus_mm, cfg)
% compute_psf_sigma - v0.1 PSF 简化合成模型
%
% PSF 几何离焦 ⊕ Airy 经验合成 (历史背景见 docs/archive/CONTEXT.md §2 / §6).
%
% 模型组成:
%   (1) 几何离焦圆盘 (uniform disk):
%       物方半径 R_geo_um = NA_obj × |z_mm| × 1000
%       single-axis second-moment equivalent Gaussian σ:
%         sigma_geo_um = R_geo_um × cfg.psf_geom_disk_to_sigma_factor   (默认 0.5)
%       注: uniform disk 半径 R, 单轴二阶矩 σ_axis² = R²/4 → σ_axis = R/2
%
%   (2) Airy 衍射:
%       一阶环半径 r_Airy_um = 0.61 × λ / NA_img
%       工程近似 Gaussian σ_Airy_um = r_Airy_um × cfg.psf_airy_sigma_factor (默认 0.42)
%       注意: 这不是严格 Airy 二阶矩, 是经验拟合系数 (峰值匹配准则).
%             v0.2 可调整或换严格 Airy 卷积.
%
%   (3) 合成 (近似两源独立 Gaussian):
%       sigma_psf_um = sqrt(sigma_geo_um² + sigma_Airy_um²)
%
% 输入:
%   z_defocus_mm   double, 离焦量 (mm), 可正可负, 函数对 z 取绝对值
%   cfg            struct, 由 cfg_default.m 提供
%
% 输出:
%   sigma_psf_sub_pix   double, PSF σ (canvas sub-pixel 单位, 用于 imgaussfilt)
%   info                struct, 各中间量, 便于审计:
%                         .R_geo_um, .sigma_geo_um
%                         .r_Airy_um, .sigma_Airy_um
%                         .sigma_psf_um, .sigma_psf_pix
%
% 量级参考 (NA=0.068, λ=0.625, p=2.5):
%   z=0:     sigma_psf ≈ 0.94 pix      (Airy dominate)
%   z=0.5:   sigma_psf ≈ 6.86 pix
%   z=1.5:   sigma_psf ≈ 20.4 pix      (E5/E6 必粘连)

    %% (1) 几何离焦圆盘项
    R_geo_um = cfg.NA_obj_dimless * abs(z_defocus_mm) * 1000;
    sigma_geo_um = R_geo_um * cfg.psf_geom_disk_to_sigma_factor;

    %% (2) Airy 衍射项 (经验 Gaussian)
    r_Airy_um = 0.61 * cfg.lambda_um / cfg.NA_img_dimless;
    sigma_Airy_um = r_Airy_um * cfg.psf_airy_sigma_factor;

    %% (3) 合成
    sigma_psf_um = sqrt(sigma_geo_um^2 + sigma_Airy_um^2);

    %% 单位换算
    sigma_psf_sub_pix = sigma_psf_um / cfg.sim_sub_pix_um;
    sigma_psf_pix     = sigma_psf_um / cfg.p_um_per_pix;

    %% info 输出, 便于调试与审计
    info.R_geo_um       = R_geo_um;
    info.sigma_geo_um   = sigma_geo_um;
    info.r_Airy_um      = r_Airy_um;
    info.sigma_Airy_um  = sigma_Airy_um;
    info.sigma_psf_um   = sigma_psf_um;
    info.sigma_psf_pix  = sigma_psf_pix;
end
