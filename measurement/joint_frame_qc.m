function g=joint_frame_qc(g,np,z,nf,c,cfg)
% ndgrid order: pattern fastest, then Z, then frame. Never move fitted centers.
nz=numel(z); m=nan(nz,2,np);
g.common_frame=false(height(g),1); g.common_z=g.common_frame;
g.local_flag=g.common_frame; g.joint_available=g.common_frame;
g.du_px=nan(height(g),1); g.dv_px=g.du_px;
for j=1:nz
 rows=find(g.z==z(j)); ix=reshape(rows,np,nf);
 good=reshape(g.ok(rows),np,nf);
 u=reshape(g.u(rows),np,nf); v=reshape(g.v(rows),np,nf);
 u(~good)=NaN; v(~good)=NaN;
 support=good & sum(good,2)>=c.min_frames;
 du=u-median(u,2,'omitnan'); dv=v-median(v,2,'omitnan');
 du(~support)=NaN; dv(~support)=NaN;
 d=[median(du,1,'omitnan')' median(dv,1,'omitnan')'];
 joint=sum(support,1)'>=c.min_patterns;
 [~,jump]=refine_frame_group(d,joint,c);
 % Confirm coherent direction on at least one anomalous axis.
 base=median(d(joint,:),1,'omitnan');
 for k=find(jump)'
  vote=false(np,1);
  for ax=1:2
   a=du(:,k); if ax==2, a=dv(:,k); end
   delta=d(k,ax)-base(ax);
   if abs(delta)>c.frame_floor_px
    vote=vote | (a-base(ax))*sign(delta)>c.frame_floor_px;
   end
  end
  jump(k)=nnz(vote)>=ceil(c.common_fraction*nnz(support(:,k)));
 end
 d(~joint,:)=0;
 for p=1:np
  ii=ix(p,:)'; uv=[u(p,:)' v(p,:)']; valid=good(p,:)';
  [~,flag]=refine_frame_group(uv-d,valid,c);
  g.local_flag(ii)=flag; g.common_frame(ii)=jump; g.joint_available(ii)=joint;
  g.du_px(ii(joint))=d(joint,1); g.dv_px(ii(joint))=d(joint,2);
  keep=valid&~flag;
  if nnz(keep)>=c.min_frames&&nnz(flag)<=floor(c.max_frame_reject_fraction*nf)
   m(j,:,p)=mean(uv(keep,:),1);
  end
 end
end
% Screen coincident leave-one-out candidates before permitting any deletion.
flag=false(nz,np); eligible=reshape(all(isfinite(m),2),nz,np);
for p=1:np
 r=refine_z_fit(z,m(:,:,p),eligible(:,p),c,cfg.pixel_um,cfg.R);
 flag(:,p)=r.flag;
end
common=sum(eligible,2)>=c.min_patterns & sum(flag,2)>=c.common_fraction*sum(eligible,2);
g.common_z=ismember(g.z,z(common));
end