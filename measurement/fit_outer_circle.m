function [uv,ok,reason]=fit_outer_circle(I,u,v,r,c)
% Radial outward intensity gradient, subpixel peak, robust free-radius circle fit.
% No Optimization Toolbox. Fit only the external boundary.
uv=[NaN NaN]; ok=false; reason='boundary';
blur=max(abs(c.z_mm))*1000*tan(asin(c.NA))/c.pixel_um;
half=min(0.30*r,ceil(blur+c.max_shift_px+3));
step=c.outer_radial_step_px; t=(0:c.outer_angles-1)'*2*pi/c.outer_angles;
rho=max(1,r-half):step:r+half;
a=ceil(max(rho)+3); x=max(1,round(u)-a):min(size(I,2),round(u)+a);
y=max(1,round(v)-a):min(size(I,1),round(v)+a);
J=double(I(y,x));
Q=interp2(J,u+cos(t)*rho-x(1)+1,v+sin(t)*rho-y(1)+1,'linear',NaN);
% Smooth radial profile lightly before differentiation; outer dark-to-bright edge.
G=(Q(:,3:end)-Q(:,1:end-2))/(2*step);
G=conv2(G,[1 2 1]/4,'same'); rr=rho(2:end-1);
pts=nan(numel(t),2); strengths=nan(numel(t),1);
for k=1:numel(t)
 g=G(k,:); g(~isfinite(g))=-Inf; [pk,j]=max(g);
 if j<=2 || j>=numel(g)-1 || ~isfinite(pk) || pk<=0, continue; end
 den=g(j-1)-2*g(j)+g(j+1);
 if ~isfinite(den) || den>=0, continue; end
 delta=.5*(g(j-1)-g(j+1))/den;
 if abs(delta)>1, continue; end
 q=rr(j)+delta*step; pts(k,:)=[cos(t(k))*q,sin(t(k))*q]; strengths(k)=pk;
end
keep=all(isfinite(pts),2);
if ~any(keep), reason='no_edge'; return; end
keep=keep & strengths>=.20*median(strengths(keep));
if nnz(keep)<c.outer_min_arc_fraction*numel(t), reason='arc_coverage'; return; end
p=[0;0;r];
for it=1:8
 X=pts(keep,:); D=X-p(1:2)'; d=hypot(D(:,1),D(:,2)); e=d-p(3);
 A=[-D./max(d,eps),-ones(size(d))];
 if rank(A)<3, reason='circle_geometry'; return; end
 s=max(.05,1.4826*median(abs(e-median(e)))); w=min(1,1.5*s./max(abs(e-median(e)),eps));
 dp=-(A.*sqrt(w))\(e.*sqrt(w)); p=p+dp;
 if norm(dp)<1e-6, break; end
end
D=pts-p(1:2)'; e=hypot(D(:,1),D(:,2))-p(3);
keep=keep & abs(e)<=max(.3,3*1.4826*median(abs(e(keep)-median(e(keep)))));
if nnz(keep)<c.outer_min_arc_fraction*numel(t), reason='arc_outliers'; return; end
% Reject large missing angular sectors.
idx=find(keep); if max(diff([idx;idx(1)+numel(t)]))>numel(t)/4, reason='arc_gap'; return; end
for it=1:5
 D=pts(keep,:)-p(1:2)'; d=hypot(D(:,1),D(:,2)); e=d-p(3);
 A=[-D./max(d,eps),-ones(size(d))]; if rank(A)<3, reason='circle_geometry'; return; end
 p=p-A\e;
end
D=pts(keep,:)-p(1:2)'; rms=sqrt(mean((hypot(D(:,1),D(:,2))-p(3)).^2));
uv=[u v]+p(1:2)'; ok=all(isfinite(uv)) && norm(p(1:2))<=c.max_shift_px && abs(p(3)-r)<=half && rms<=c.outer_max_rms_px;
reason='ok'; if ~ok, reason='circle_residual'; end
end
