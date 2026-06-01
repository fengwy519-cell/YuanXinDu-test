function template = apply_psf_to_template(mask, psf_kernel, opts)
% apply_psf_to_template  (Task 2) 把理想 mask 与 PSF 核卷积, 输出归一化模板
%
% 用法:
%   T = apply_psf_to_template(mask, psf_kernel);
%   T = apply_psf_to_template(mask, psf_kernel, struct('normalize', 'peak'));
%
% 输入:
%   mask         [N × N] double ∈ [0,1], 由 render_ideal_pattern_mask 给出
%   psf_kernel   [K × K] double, 由 build_psf_kernel_gaussian 给出 (sum=1)
%   opts         (可选) struct:
%                  .normalize  'peak' (默认) → max(template) = 1
%                              'none'         → 保持卷积原值 (<= 1, 因 PSF 平滑会降峰)
%
% 输出:
%   template     [N × N] double ∈ [0, 1]
%                1 = PSF 平滑后的暗特征中心 (最暗处)
%                0 = 远离特征的背景
%
% 实现:
%   conv2(mask, kernel, 'same'), 之后按 'normalize' 处理.
%   注意: mask 边缘 conv 会有"截断"造成的衰减; 一般 NCC 用 'normalize=peak'
%   后这层衰减可忽略.

if nargin < 3 || isempty(opts), opts = struct(); end
if ~isfield(opts, 'normalize'), opts.normalize = 'peak'; end

assert(ismatrix(mask) && isnumeric(mask), ...
    'apply_psf_to_template: mask must be 2D numeric');
assert(ismatrix(psf_kernel) && isnumeric(psf_kernel), ...
    'apply_psf_to_template: psf_kernel must be 2D numeric');

% conv2 'same' 输出与 mask 同尺寸. PSF 核已归一化 (sum=1), 故卷积输出值 ∈ [0,1]
% (mask 也在 [0,1] 内). conv2 数值实现是 valid sum 的扩展, 不依赖 IPT.
template = conv2(double(mask), double(psf_kernel), 'same');

% --- 归一化 ---
switch opts.normalize
    case 'peak'
        peak = max(template(:));
        if peak > 0
            template = template / peak;
        end
    case 'none'
        % 不动
    otherwise
        error('apply_psf_to_template:bad_normalize', ...
            'unknown normalize mode: %s', opts.normalize);
end

end
