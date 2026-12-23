function [B,t,J]=binarize_raw_frame(I,c)
% Dark pattern in the native grayscale image; mask foreground is true.
% No resize, erosion, dilation or per-frame min-max contrast stretching.
J=esf_grayscale(I,c);
if min(J(:))==max(J(:)), B=false(size(J)); t=NaN; return; end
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
t=min(65535,max(0,t)); B=double(J)<=t;
end
