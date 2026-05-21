function I_canvas_blurred = apply_PSF(I_canvas, sigma_psf_sub_pix)
% apply_PSF - 对超采样画布应用 PSF 高斯卷积
%
% v0.1 实现: 各向同性 2D Gaussian 卷积. 用 Image Processing Toolbox 的
% imgaussfilt, 边界默认 'replicate' (复制边界值, 适合背景为常数的情况).
%
% σ 必须以 sub-pixel 为单位 (与 canvas 同 grid).
%
% 输入:
%   I_canvas              [N x N] double, 超采样画布上的归一化亮度图
%   sigma_psf_sub_pix     double, PSF σ 以 sub-pixel 为单位
%                          (= sigma_psf_um / cfg.sim_sub_pix_um)
%
% 输出:
%   I_canvas_blurred      [N x N] double, 卷积后画布
%
% 注意:
%   - σ < ~0.5 时 imgaussfilt 内核退化, 但仍数值正确 (近似 δ).
%   - 大 σ (z=1.5 mm, σ ≈ 200 sub-pix) 会很慢, 但本周不优化.
%   - imgaussfilt 默认 'FilterDomain'='auto', 大核会自动用 'frequency'.

    % 防御性: σ 必须为正实数标量
    assert(isscalar(sigma_psf_sub_pix) && isreal(sigma_psf_sub_pix) && sigma_psf_sub_pix >= 0, ...
        'apply_PSF: sigma_psf_sub_pix must be non-negative real scalar');

    if sigma_psf_sub_pix < eps
        % σ ≈ 0, 卷积近似为恒等. 直接返回, 避免 imgaussfilt 警告.
        I_canvas_blurred = I_canvas;
        return;
    end

    I_canvas_blurred = imgaussfilt(I_canvas, sigma_psf_sub_pix);
end
