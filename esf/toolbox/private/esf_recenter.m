function [center,widths,radius,d]=esf_recenter(gray,seed,r,c)
% Each pass samples the SAME grayscale page at the fixed reference radius.
% No thresholded pixels or resampled images enter the ESF fit.
passes=1; % V1.1 and V1.2 have no outer iteration settings.
if isfield(c,'esf_passes'), passes=c.esf_passes; end
assert(ismember(passes,[1 3 5 10]),'Unsupported number of ESF passes');
if passes>1
 assert(isscalar(c.esf_tol_px)&&isfinite(c.esf_tol_px)&&c.esf_tol_px>0);
end
d=struct('first',nan(1,3),'passes',0,'step',NaN,'rays',0,'status',"esf_failed");
center=nan(1,3); widths=nan(1,4); radius=NaN;
d.trace=nan(passes,4); % u,v,radial RMS,step; only admissible updates
origin=seed;
for j=1:passes
 [fit,w,rad,n]=locator_frame(gray,origin,r);
 if j==1, d.first=fit; end
 d.passes=j; d.rays=n; d.step=NaN;
 if ~all(isfinite(fit)), d.status="esf_failed"; return; end
 d.step=norm(fit(1:2)-origin);
 if passes==1
  d.status="single";
 elseif norm(fit(1:2)-seed)>.8*min(20,.43*r)
  % Keep the solution inside the original radial edge search interval.
  d.status="outside_window"; return
 end
 d.trace(j,:)=[fit d.step];
 if passes==1||d.step<=c.esf_tol_px
  if passes>1, d.status="converged"; end
 else
  origin=fit(1:2); d.status="not_converged"; continue
 end
 center=fit; widths=w; radius=rad;
 return
end
end
