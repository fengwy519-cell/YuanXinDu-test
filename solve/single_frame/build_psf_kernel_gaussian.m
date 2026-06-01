function kernel = build_psf_kernel_gaussian(sigma_pix, opts)
% build_psf_kernel_gaussian  (Task 2) 构造各向同性高斯 PSF 核 (用于模板卷积)
%
% 用法:
%   k = build_psf_kernel_gaussian(sigma_pix);
%   k = build_psf_kernel_gaussian(sigma_pix, struct('radius_factor', 4));
%
% 输入:
%   sigma_pix      标量, PSF σ (pix), 必须 >= 0
%   opts           (可选) struct:
%                    .radius_factor   核截断半径 = ceil(factor × sigma_pix) (默认 3)
%                                     factor=3 覆盖 ~99.7% 能量
%                    .min_size        最小核尺寸 (默认 3, 必须奇数)
%
% 输出:
%   kernel         [K × K] double, 奇数尺寸 K, sum(kernel(:)) = 1
%                  K = max(min_size, 2*ceil(radius_factor*sigma_pix) + 1)
%
% 特殊处理:
%   sigma_pix < eps  →  返回 1×1 单位核 [1.0] (delta function, 无模糊)
%
% 与仿真器 apply_PSF 的区别:
%   - 仿真器内 imgaussfilt 用浮点 σ + 自动核尺寸, 走 IPT 实现
%   - 本函数显式构造数组核 + 显式归一化, 输出 K×K 浮点矩阵
%   - 调用方用 conv2(template, kernel, 'same') 卷积, 不依赖 IPT
%   故意走不同路径, 减少 inverse-crime 风险.

if nargin < 2 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'radius_factor'), opts.radius_factor = 3; end
if ~isfield(opts, 'min_size'),      opts.min_size      = 3; end

assert(isscalar(sigma_pix) && isnumeric(sigma_pix) && sigma_pix >= 0, ...
    'build_psf_kernel_gaussian: sigma_pix must be non-negative scalar');
assert(opts.radius_factor > 0, ...
    'build_psf_kernel_gaussian: radius_factor must be positive');
assert(mod(opts.min_size, 2) == 1 && opts.min_size >= 1, ...
    'build_psf_kernel_gaussian: min_size must be odd >=1');

% --- delta function 路径 (sigma ~ 0) ---
if sigma_pix < 1e-9
    kernel = 1.0;
    return;
end

% --- 计算核半径 (奇数尺寸保证有中心点) ---
r = max( (opts.min_size - 1) / 2, ceil(opts.radius_factor * sigma_pix) );
K = 2 * r + 1;

% --- 构造 2D 高斯 ---
[gx, gy] = meshgrid(-r:r, -r:r);
kernel = exp(-(gx.^2 + gy.^2) / (2 * sigma_pix^2));

% --- 归一化, sum = 1 ---
s = sum(kernel(:));
if s > 0
    kernel = kernel / s;
else
    % 极端边界 (理论不应到), 退回 delta
    kernel = zeros(K, K);
    kernel(r + 1, r + 1) = 1.0;
end

end
