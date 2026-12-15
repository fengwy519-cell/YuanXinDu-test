function [uv,ok,reason,rad,rms,arc]=fit_mask_center(B,u,v,r,c,method)
% Complete circles only. Sixth output retained for legacy callers.
arc=NaN;
[uv,ok,reason,rad,rms]=fit_full(B,u,v,r,c,method);
if ok, arc=360; end
end
function [uv,ok,reason,rad,rms]=fit_full(B,u,v,r,c,method)
uv=[NaN NaN]; ok=false; reason='no_component'; rad=NaN; rms=NaN;
a=ceil(r*c.mask_radius_ratio(2)+c.max_shift_px+3);
x=max(1,round(u)-a):min(size(B,2),round(u)+a);
y=max(1,round(v)-a):min(size(B,1),round(v)+a);
J=imfill(B(y,x),'holes');
% Block a boundary-connected target before clearing borders; otherwise
% an intact inner ring could silently replace the clipped outer ring.
if strcmp(method,'outer')&&(x(1)==1||x(end)==size(B,2)||y(1)==1||y(end)==size(B,1))
 CC0=bwconncomp(J,8); [xx,yy]=meshgrid(x-u,y-v); dist=hypot(xx,yy);
 real=[x(1)==1,x(end)==size(B,2),y(1)==1,y(end)==size(B,1)];
 for k0=1:CC0.NumObjects
  M0=false(size(J)); M0(CC0.PixelIdxList{k0})=true;
  touch=[any(M0(:,1)),any(M0(:,end)),any(M0(1,:)),any(M0(end,:))];
  if any(touch&real)&&nnz(M0&(dist<=r*c.mask_radius_ratio(2)))>=max(10,.025*pi*r^2)&&nnz(M0&(dist<=r+c.max_shift_px))>=max(8,.015*pi*r^2)
   reason='boundary_component'; return;
  end
 end
end
J=imclearborder(J,8);
CC=bwconncomp(J,8); S=regionprops(CC,'Area','Centroid','Perimeter');
if isempty(S), return; end
cent=vertcat(S.Centroid)+[x(1)-1 y(1)-1]; dist=hypot(cent(:,1)-u,cent(:,2)-v);
rr=sqrt([S.Area]'/pi); circ=4*pi*[S.Area]'./max(eps,[S.Perimeter]'.^2);
cand=find(dist<=c.max_shift_px & rr>=r*c.mask_radius_ratio(1) & rr<=r*c.mask_radius_ratio(2) & circ>=c.mask_min_circularity);
if isempty(cand), reason='component_geometry'; return; end
if numel(cand)>1, reason='ambiguous_component'; return; end
k=cand(1); rad=rr(k); uv=cent(k,:);
if strcmp(method,'binary'), ok=true; reason='ok'; return; end
% Extract half-pixel isocontour of the filled mask, not pixel-center boundary.
M=false(size(J)); M(CC.PixelIdxList{k})=true;
C=contourc(double(M),[.5 .5]); j=1; pts=[];
while j<size(C,2)
 n=C(2,j); q=C(:,j+1:j+n)'; j=j+n+1;
 if size(q,1)>size(pts,1), pts=q; end
end
if size(pts,1)<20 || norm(pts(1,:)-pts(end,:))>1e-6, reason='open_contour'; return; end
pts=pts(1:end-1,:)+[x(1)-1-u,y(1)-1-v];
% Free radius and center, robust geometric fit. Equal angular bins reduce
% grid-direction sampling bias; no fixed focus radius in the objective.
p=[uv(1)-u;uv(2)-v;rad];
for it=1:12
 D=pts-p(1:2)'; d=hypot(D(:,1),D(:,2)); e=d-p(3);
 ang=mod(atan2(D(:,2),D(:,1)),2*pi); bins=min(72,1+floor(ang/(2*pi)*72));
 counts=accumarray(bins,1,[72 1]); w=1./counts(bins);
 s=max(.15,1.4826*median(abs(e-median(e)))); w=w.*min(1,1.5*s./max(abs(e),eps));
 A=[-D./max(d,eps),-ones(size(d))]; if rank(A)<3, reason='circle_geometry'; return; end
 dp=-(A.*sqrt(w))\(e.*sqrt(w)); p=p+dp;
 if norm(dp)<1e-7, break; end
end
D=pts-p(1:2)'; e=hypot(D(:,1),D(:,2))-p(3); rms=sqrt(mean(e.^2));
rad=p(3); uv=[u v]+p(1:2)';
ok=all(isfinite(p)) && norm(p(1:2))<=c.max_shift_px && rad>=r*c.mask_radius_ratio(1) && rad<=r*c.mask_radius_ratio(2) && rms<=c.mask_circle_rms_px;
reason='ok'; if ~ok, reason='mask_circle_residual'; end
end
