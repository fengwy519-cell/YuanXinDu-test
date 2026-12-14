function export_recognition_stack(src,dst,q,f)
% True measured center and fitted/equivalent radius, native pixel grid.
% Green: geometry+frame+Z used; orange: statistically flagged; blue:
% geometry valid but not used in final fit; yellow X: failed geometry.
P=q.detected{f}; F=q.frames(q.frames.fov==f,:); Z=q.zstats(q.zstats.fov==f,:);
info=imfinfo(src); c=q.config; T=q.patterns(q.patterns.fov==f,:);
for j=1:numel(info)
 iz=ceil(j/c.nframe); k=mod(j-1,c.nframe)+1; z=c.z_mm(iz);
 B=imread(src,j,'Info',info)>0; g=uint8(~B).*255; rgb=repmat(g,1,1,3); H=size(B,1); W=size(B,2);
 a=F(F.z==z&F.frame==k,:); zz=Z(Z.z==z,:);
 [ok,ix]=ismember(P.id,a.id); [okz,iz0]=ismember(P.id,zz.id); [okt,it]=ismember(P.id,T.id);
 assert(all(ok&okz&okt),'Missing per-frame record');
 for p=1:height(P)
  row=a(ix(p),:); zs=zz(iz0(p),:);
  if row.ok&&isfinite(row.u)&&isfinite(row.v)
   color=[0 220 0]; if row.stat_flag, color=[255 140 0];
   elseif ~row.stat_keep||~zs.fit_used||~T.ok(it(p)), color=[0 130 255]; end
   x=round(row.u); y=round(row.v); r=row.radius_px;
   if isfinite(r)&&r>0
    ang=0:.025:2*pi; rgb=paint(rgb,round(row.u+r*cos(ang)),round(row.v+r*sin(ang)),color,H,W);
   end
   d=-6:6; rgb=paint(rgb,[x+d,repmat(x,1,13)],[repmat(y,1,13),y+d],color,H,W);
  else
   x=round(P.u(p)); y=round(P.v(p)); d=-6:6;
   rgb=paint(rgb,[x+d,x+d],[y+d,y-d],[255 200 0],H,W);
  end
 end
 if j==1, imwrite(rgb,dst,'Compression','lzw'); else, imwrite(rgb,dst,'WriteMode','append','Compression','lzw'); end
end
end
function rgb=paint(rgb,x,y,color,H,W)
valid=x>=1&x<=W&y>=1&y<=H;
idx=sub2ind([H W],y(valid),x(valid));
for k=1:3, rgb(idx+(k-1)*H*W)=uint8(color(k)); end
end
