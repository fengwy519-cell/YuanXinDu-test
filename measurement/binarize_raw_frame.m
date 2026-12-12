function [B,t,J]=binarize_raw_frame(I,c)
% Dark pattern in the native grayscale image; mask foreground is true.
% No resize, erosion, dilation or per-frame min-max contrast stretching.
assert(isa(I,'uint16')&&ismatrix(I),'Expected native uint16 grayscale');
n=c.denoise_median_size;
assert(isscalar(n)&&n>=1&&mod(n,2)==1,'Median size must be positive odd');
J=I; if n>1, J=medfilt2(I,[n n],'symmetric'); end
if min(J(:))==max(J(:)), B=false(size(J)); t=NaN; return; end
switch lower(c.threshold_method)
 case 'otsu'
  t=graythresh(J)*65535;
 case 'isodata'
  % Classic iterative intermeans on a 256-bin histogram. Not a bit-exact
  % implementation of ImageJ Default (which has histogram-specific rules).
  h=double(imhist(J,256)); x=(0:255)'*257;
  t=sum(h.*x)/sum(h);
  for k=1:100
   a=x<=t; b=~a;
   if sum(h(a))==0||sum(h(b))==0, break; end
   tn=(sum(h(a).*x(a))/sum(h(a))+sum(h(b).*x(b))/sum(h(b)))/2;
   if abs(tn-t)<.5, t=tn; break; end
   t=tn;
  end
 otherwise, error('threshold_method must be isodata or otsu');
end
B=double(J)<=t;
end
