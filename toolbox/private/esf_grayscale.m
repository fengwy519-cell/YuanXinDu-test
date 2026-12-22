function J=esf_grayscale(I,c)
% Keep sensor DN. The same optional median filter is used for fitting and review.
assert(isa(I,'uint16')&&ismatrix(I),'请输入单通道 16 位灰度图。');
n=c.denoise_median_size;
assert(isscalar(n)&&n>=1&&mod(n,2)==1,'Median size must be positive odd');
J=I;
if n>1, J=medfilt2(I,[n n],'symmetric'); end
end
