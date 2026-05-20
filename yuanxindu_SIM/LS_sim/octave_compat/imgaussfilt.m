function I_out = imgaussfilt(I, sigma)
% imgaussfilt - Octave 兼容 shim (仅本地验证用, 不进 src/)
% MATLAB 的 imgaussfilt 来自 Image Processing Toolbox.
% 默认 'FilterDomain'='auto': 小内核用 spatial, 大内核切 frequency domain.
% 此 shim 复制相同行为.

    if sigma < eps
        I_out = I;
        return;
    end

    % 内核半径: MATLAB 默认 'FilterSize' = 2*ceil(2*sigma)+1
    hsize = 2 * ceil(2 * sigma) + 1;

    % 大内核切 FFT (经验阈值: 内核边长 > ~40 时 spatial 太慢)
    if hsize > 40
        I_out = gauss_filt_fft(double(I), sigma);
    else
        h = fspecial('gaussian', [hsize, hsize], sigma);
        I_out = imfilter(double(I), h, 'replicate', 'same');
    end
end

function I_out = gauss_filt_fft(I, sigma)
% FFT 频域高斯滤波, replicate padding.
    [M, N] = size(I);
    pad = ceil(3 * sigma);   % 边界 padding 抑制周期性 ringing

    % Replicate padding
    Ip = padarray_replicate(I, [pad, pad]);
    [Mp, Np] = size(Ip);

    % 频域 Gaussian 滤波器 (zero-mean, σ in pixels)
    fx = ifftshift((-floor(Np/2):ceil(Np/2)-1)) / Np;
    fy = ifftshift((-floor(Mp/2):ceil(Mp/2)-1)) / Mp;
    [FX, FY] = meshgrid(fx, fy);
    H = exp(-2 * pi^2 * sigma^2 * (FX.^2 + FY.^2));

    Fp = fft2(Ip);
    Ip_out = real(ifft2(Fp .* H));
    I_out = Ip_out(pad+1:pad+M, pad+1:pad+N);
end

function Ip = padarray_replicate(I, padsz)
    [M, N] = size(I);
    pr = padsz(1); pc = padsz(2);
    Ip = zeros(M + 2*pr, N + 2*pc, 'like', I);
    % 中心
    Ip(pr+1:pr+M, pc+1:pc+N) = I;
    % 上/下
    Ip(1:pr,         pc+1:pc+N) = repmat(I(1,   :), pr, 1);
    Ip(pr+M+1:end,   pc+1:pc+N) = repmat(I(end, :), pr, 1);
    % 左/右
    Ip(pr+1:pr+M, 1:pc)         = repmat(I(:, 1),   1, pc);
    Ip(pr+1:pr+M, pc+N+1:end)   = repmat(I(:, end), 1, pc);
    % 角
    Ip(1:pr,         1:pc)         = I(1,   1);
    Ip(1:pr,         pc+N+1:end)   = I(1,   end);
    Ip(pr+M+1:end,   1:pc)         = I(end, 1);
    Ip(pr+M+1:end,   pc+N+1:end)   = I(end, end);
end
