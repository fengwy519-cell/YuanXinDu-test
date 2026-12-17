function [L,Z,profiles]=edge_images(q,T,paths)
% One pass per TIFF. Use the original frame mask, verify each retained fit.
g=q.config; F=q.frames; Z=q.zstats; L=Z(:,{'fov','id','z','n','fit_used'});
names={'rays','global_du','global_dv','local_du','local_dv','global_radius','local_radius','width_px', ...
 'right_dn','bottom_dn','left_dn','top_dn','right_width','bottom_width','left_width','top_width','dark_dn','bright_dn','half_span'};
A=nan(height(F),19); profiles=nan(height(Z),4,81);
[found,idx]=ismember([F.fov F.id],[T.fov T.id],'rows'); assert(all(found));
[found,zi]=ismember([F.fov F.id F.z],[Z.fov Z.id Z.z],'rows'); assert(all(found));
for f=1:numel(paths)
 info=imfinfo(paths{f}); C=q.coverage(q.coverage.fov==f,:);
 assert(numel(info)==numel(g.z_mm)*g.nframe&&info(1).Width==C.width_px&& ...
  info(1).Height==C.height_px&&info(1).BitDepth==16,'F%d 的 TIFF 页数、尺寸或位深不符',f);
 for j=1:numel(g.z_mm)
  fprintf('外圆灰度  F%d/%d  Z %g mm\n',f,numel(paths),g.z_mm(j)); drawnow;
  ix=find(F.fov==f&F.z==g.z_mm(j)&F.stat_keep);
  acc=zeros(height(T),4,81); count=zeros(height(T),4,81);
  for frame=1:g.nframe
   rows=ix(F.frame(ix)==frame); if isempty(rows), continue; end
   page=(j-1)*g.nframe+frame;
   [B,dn,J]=binarize_raw_frame(imread(paths{f},page,'Info',info),g);
   for i=rows'
    a=idx(i);
    [uv,ok,~,~,rms]=fit_mask_center(B,T.u_ref(a),T.v_ref(a),T.radius_px(a),g,'outer');
    assert(ok&&norm(uv-[F.u(i) F.v(i)])<1e-4&&abs(rms-F.circle_rms_px(i))<1e-4, ...
     'F%d ID%d 第%d页无法复现原圆心，请核对 TIFF 或版本',f,T.id(a),page);
    [v,p]=edge_profile(J,uv,T.radius_px(a),dn); A(i,:)=v;
    valid=isfinite(p); p(~valid)=0;
    acc(a,:,:)=acc(a,:,:)+reshape(p,1,4,81);
    count(a,:,:)=count(a,:,:)+reshape(valid,1,4,81);
   end
  end
  if ~isempty(ix)
   [~,one]=unique(zi(ix)); rows=ix(one);
   profiles(zi(rows),:,:)=acc(idx(rows),:,:)./count(idx(rows),:,:);
  end
 end
end
L.edge_n=zeros(height(Z),1); V=nan(height(Z),19);
for j=1:height(Z)
 k=find(zi==j&F.stat_keep&isfinite(A(:,4))); L.edge_n(j)=numel(k);
 if isempty(k)||numel(k)~=Z.n(j)
  Z.u(j)=NaN; Z.v(j)=NaN; continue
 end
 V(j,:)=mean(A(k,:),1,'omitnan');
 xy=[F.u(k) F.v(k)]+A(k,4:5);
 Z.u(j)=mean(xy(:,1)); Z.v(j)=mean(xy(:,2));
 Z.sd_u(j)=std(xy(:,1)); Z.sd_v(j)=std(xy(:,2));
end
L=[L array2table(V,'VariableNames',names)];
end
