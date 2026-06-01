function [I_DN_uint16, B_DN] = add_background_and_noise(I_downsampled, params, cfg) %#ok<INUSD>
% add_background_and_noise - 背景倾斜 + 高斯噪声 + 12-bit DN 量化
%
% v0.1 简化: 单一等效高斯噪声 (不含 Poisson/PRNU/DSNU/dark).
% 12-bit clip 到 [0, 4095], 输出 uint16.
%
% 模型:
%   1. 背景 DN 平面 (相对 patch 中心):
%        B(u, v) = bg_DN + tilt_u * (U - u_c) + tilt_v * (V - v_c)
%   2. 透射: 亮区像素值 = B, 暗区接近 0 (高对比度遮光):
%        I_clean = I_downsampled .* B
%   3. 加噪 (显式 rng):
%        I_noisy = I_clean + sigma_noise * randn(...)
%   4. 12-bit 量化, clip 到 [0, 4095], uint16
%
% 输入:
%   I_downsampled    [N_pix x N_pix] double, 范围 [0, 1] 归一化亮度
%   params           struct, 需要字段:
%                      .bg_DN, .bg_tilt_u_DN_per_pix, .bg_tilt_v_DN_per_pix
%                      .sigma_noise_DN, .seed
%   cfg              struct (本函数当前未直接使用, 保留接口供 v0.2 扩展)
%
% 输出:
%   I_DN_uint16      [N_pix x N_pix] uint16, 12-bit DN 图 (0-4095)
%   B_DN             [N_pix x N_pix] double, 背景平面 (调试用)

    N_pix = size(I_downsampled, 1);
    assert(size(I_downsampled, 2) == N_pix, ...
        'add_background_and_noise: input must be square');

    % patch 中心参考 (注意 u 和 v 方向都用各自的中心)
    [U, V] = meshgrid(1:N_pix, 1:N_pix);
    u_c_pix = N_pix / 2 + 0.5;
    v_c_pix = N_pix / 2 + 0.5;

    % 背景平面: 注意 v 方向用 v_c_pix (修正 v0.1.1 prompt 中的笔误)
    B_DN = params.bg_DN ...
         + params.bg_tilt_u_DN_per_pix * (U - u_c_pix) ...
         + params.bg_tilt_v_DN_per_pix * (V - v_c_pix);

    % stress (Task 6): 背景二次曲率 (拟合假设平面 → 失配质心拉偏). 无 stress/0 → 跳过, bit-exact.
    if isfield(params, 'stress') && isstruct(params.stress) ...
            && isfield(params.stress, 'bg_curvature_DN_per_pix2') ...
            && params.stress.bg_curvature_DN_per_pix2 ~= 0
        B_DN = B_DN + params.stress.bg_curvature_DN_per_pix2 ...
                    * ((U - u_c_pix).^2 + (V - v_c_pix).^2);
    end

    % 亮暗调制
    I_DN_clean = I_downsampled .* B_DN;

    % 加噪 (显式 rng, 保证可复现)
    rng(params.seed);
    I_DN_noisy = I_DN_clean + params.sigma_noise_DN * randn(size(I_DN_clean));

    % 12-bit clip 与 uint16 量化
    I_DN_uint16 = uint16(round(max(0, min(4095, I_DN_noisy))));
end
