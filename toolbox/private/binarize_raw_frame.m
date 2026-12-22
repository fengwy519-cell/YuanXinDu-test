function [B,t,J,t0]=binarize_raw_frame(I,c)
% Dark pattern in the native grayscale image; mask foreground is true.
% No resize, erosion, dilation or per-frame min-max contrast stretching.
assert(isa(I,'uint16')&&ismatrix(I),'Expected native uint16 grayscale');
n=c.denoise_median_size;
assert(isscalar(n)&&n>=1&&mod(n,2)==1,'Median size must be positive odd');
if ~isfield(c,'threshold_offset_dn'), c.threshold_offset_dn=0; end
if ~isfield(c,'threshold_fixed_dn'), c.threshold_fixed_dn=32768; end
if ~isfield(c,'threshold_hist_bins'), c.threshold_hist_bins=256; end
assert(isscalar(c.threshold_offset_dn)&&isfinite(c.threshold_offset_dn),'Invalid threshold offset');
assert(isscalar(c.threshold_fixed_dn)&&isfinite(c.threshold_fixed_dn)&&c.threshold_fixed_dn>=0&&c.threshold_fixed_dn<=65535,'Invalid fixed threshold');
assert(ismember(c.threshold_hist_bins,[256 1024 4096 65536]),'Unsupported IsoData histogram resolution');
J=I; if n>1, J=medfilt2(I,[n n],'symmetric'); end
if min(J(:))==max(J(:)), B=false(size(J)); t=NaN; t0=NaN; return; end
switch lower(c.threshold_method)
 case 'fixed'
  t=c.threshold_fixed_dn;
 case 'otsu'
  t=graythresh(J)*65535;
 case 'isodata'
  % Classic iterative intermeans on a 256-bin histogram. Not a bit-exact
  % implementation of ImageJ Default (which has histogram-specific rules).
  h=double(imhist(J,c.threshold_hist_bins)); x=linspace(0,65535,c.threshold_hist_bins)';
  t=sum(h.*x)/sum(h);
  for k=1:100
   a=x<=t; b=~a;
   if sum(h(a))==0||sum(h(b))==0, break; end
   tn=(sum(h(a).*x(a))/sum(h(a))+sum(h(b).*x(b))/sum(h(b)))/2;
   if abs(tn-t)<.5, t=tn; break; end
   t=tn;
  end
 otherwise, error('threshold_method must be isodata, otsu or fixed');
end
t0=t; if ~strcmpi(c.threshold_method,'fixed'), t=t+c.threshold_offset_dn; end
t=min(65535,max(0,t)); B=double(J)<=t;
end
