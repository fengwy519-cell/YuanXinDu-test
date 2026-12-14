function [uv,ok,reason,rad,rms,arc]=fit_partial_mask_circle(B,u,v,r,c)
% Sensor/cropped-image boundary only; never admit a local ROI clipping edge.
uv=[NaN NaN]; ok=false; reason='partial_no_component'; rad=NaN; rms=NaN; arc=NaN;
H=size(B,1); W=size(B,2); a=ceil(r*c.mask_radius_ratio(2)+c.max_shift_px+3);
x=max(1,round(u)-a):min(W,round(u)+a); y=max(1,round(v)-a):min(H,round(v)+a);
J=imfill(B(y,x),'holes'); CC=bwconncomp(J,8); cand=[]; pp={};
for k=1:CC.NumObjects
 M=false(size(J)); M(CC.PixelIdxList{k})=true;
 touch=[any(M(:,1)),any(M(:,end)),any(M(1,:)),any(M(end,:))];
 real=[x(1)==1,x(end)==W,y(1)==1,y(end)==H];
 if ~any(touch&real), continue; end
 % Even a thin clipped outer ring should block accidental inner-ring fits.
 [xx,yy]=meshgrid(x-u,y-v); dist=hypot(xx,yy); inside=dist<=r;
 if nnz(M&(dist<=r*c.mask_radius_ratio(2)))<max(10,.025*pi*r^2), continue; end
 if nnz(M&(dist<=r+c.max_shift_px))<max(8,.015*pi*r^2), continue; end
 reason='partial_geometry';
 if any(touch&~real)||nnz(M&inside)<.35*pi*r^2||nnz(M)>pi*(r*c.mask_radius_ratio(2))^2, continue; end
 % Padded contour closes across the artificial cut. Remove every point
 % within guard distance of physical boundaries before fitting.
 C=contourc(double(padarray(M,[1 1],0,'both')),[.5 .5]); j=1; pts=[];
 while j<size(C,2)
  n=C(2,j); q=C(:,j+1:j+n)'; j=j+n+1;
  if size(q,1)>size(pts,1), pts=q; end
 end
 if size(pts,1)<20, continue; end
 pts=pts+[x(1)-2,y(1)-2]; g=c.partial_border_guard_px;
 keep=pts(:,1)>.5+g&pts(:,1)<W+.5-g&pts(:,2)>.5+g&pts(:,2)<H+.5-g;
 pts=pts(keep,:)-[u v]; if size(pts,1)<20, continue; end
 cand(end+1)=k; pp{end+1}=pts;
end
if numel(cand)~=1, if numel(cand)>1, reason='partial_ambiguous'; end; return; end
pts=pp{1}; p=[0;0;r];
for it=1:20
 D=pts-p(1:2)'; d=hypot(D(:,1),D(:,2)); e=d-p(3);
 ang=mod(atan2(D(:,2),D(:,1)),2*pi); bins=min(72,1+floor(ang/(2*pi)*72));
 count=accumarray(bins,1,[72 1]); s=max(.15,1.4826*median(abs(e-median(e))));
 w=min(1,1.5*s./max(abs(e),eps))./count(bins);
 A=[-D./max(d,eps),-ones(size(d))]; Aw=A.*sqrt(w);
 if rank(Aw)<3||any(~isfinite(p)), reason='partial_geometry'; return; end
 dp=-Aw\(e.*sqrt(w)); p=p+dp; if norm(dp)<1e-7, break; end
end
D=pts-p(1:2)'; d=hypot(D(:,1),D(:,2)); e=d-p(3);
rms=sqrt(mean(e.^2)); rad=p(3); uv=[u v]+p(1:2)';
% Estimate observed angular coverage from near-circle inliers, not chord or burr.
s=max(.15,1.4826*median(abs(e-median(e)))); in=abs(e)<=max(.6,2.5*s);
ang=mod(atan2(D(in,2),D(in,1)),2*pi); bins=min(72,1+floor(ang/(2*pi)*72));
if numel(ang)<3, reason='partial_arc'; return; end
ang=sort(ang); gap=diff([ang;ang(1)+2*pi]);
% Conservative angular span of sampled connected arcs: do not count gaps >7.5 deg.
arc=min(359.999,sum(gap(gap<=7.5*pi/180))*180/pi); A=[-D(in,:)./max(d(in),eps),-ones(nnz(in),1)];
if ~all(isfinite(p))||norm(p(1:2))>c.max_shift_px||rad<r*c.mask_radius_ratio(1)||rad>r*c.mask_radius_ratio(2)
 reason='partial_geometry'; return;
end
if arc<=max(240,c.partial_min_arc_deg), reason='partial_arc'; return; end
if rank(A)<3||cond(A)>c.partial_max_condition, reason='partial_condition'; return; end
if rms>c.mask_circle_rms_px, reason='partial_rms'; return; end
ok=true; reason='partial_ok';
end
