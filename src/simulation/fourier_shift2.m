function I_shifted = fourier_shift2(I, du_pix, dv_pix)
% fourier_shift2 - 通过 FFT 相位乘法实现 2D 子像素位移 (备用工具)
%
% v0.1 备用工具: 当需要对已有图像做 sub-pixel 整体位移时使用.
% 本周主流程 simulate_A2_patch 通过修改 u_true_pix / v_true_pix 在
% 解析渲染阶段处理位移, 不依赖此函数. 此处实现仅为完整性.
%
% 注意:
%   - I 必须为 double (或可转 double).
%   - 周期性边界 (FFT 假设), 边缘可能出现 ringing. 若需避免, 先 zero-pad.
%   - 仅对实数图像, 取实部.
%
% 输入:
%   I        [M x N] double, 输入图像
%   du_pix   double, 沿 u (列) 的位移量, 正向右
%   dv_pix   double, 沿 v (行) 的位移量, 正向下
%
% 输出:
%   I_shifted   [M x N] double, 位移后的图像
%
% 公式:
%   F_shifted(kx, ky) = F(kx, ky) × exp(-2πi(kx·du + ky·dv))
%   I_shifted = real( ifft2(F_shifted) )

    [M, N] = size(I);

    % 频率坐标 (循环排列, 与 fft2 输出一致)
    %   k = [0:floor(N/2)-1, -floor(N/2):-1] / N
    % 用 ifftshift 把中心化频率向量 (-N/2 .. N/2-1) 翻成 fft 默认的循环顺序,
    % 与 fft2(I) 的频率索引对齐, 避免出现整数频率偏移.
    kx_vec = ifftshift((-floor(N/2):ceil(N/2)-1)) / N;
    ky_vec = ifftshift((-floor(M/2):ceil(M/2)-1)) / M;
    [KX, KY] = meshgrid(kx_vec, ky_vec);

    % FFT 域相位乘法
    F = fft2(double(I));
    F_shifted = F .* exp(-2i * pi * (KX * du_pix + KY * dv_pix));

    % 反变换并取实部
    I_shifted = real(ifft2(F_shifted));
end
