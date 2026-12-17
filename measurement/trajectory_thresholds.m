function [H,C]=trajectory_thresholds(q,P,z,U,V,keep,opt)
% Baseline versus each cached method/DN on paired frames. No change to QC.
H=table(); C=table(); g=q.config; nf=g.nframe; nz=numel(z);
[~,order]=sort(g.z_mm(:)); p=g.pixel_um; nmin=q.refine_config.min_frames;
for f=unique(P.fov)'
 path=""; state="未启用"; trials=0; count=0;
 if opt.thresholds
  try
   assert(isfield(q,'study_paths')&&numel(q.study_paths)>=f,'缺少候选路径');
   paths=resolve_outer_studies(q.study_paths(f),opt.study_root); path=string(paths{1});
   data=load(paths{1},'r'); r=data.r; cfg=r.config;
   assert(isequaln(r.reference,q.detected{f})&&isequal(cfg.z_mm(:),g.z_mm(:))&& ...
    cfg.nframe==nf&&cfg.denoise_median_size==g.denoise_median_size&& ...
    cfg.threshold_hist_bins==g.threshold_hist_bins&&cfg.x_mm(1)==g.x_mm(f),'参考图案或采集设置不符');
   method=string(r.variants.threshold_method); dn=cfg.threshold_offset_dn+r.variants.delta_DN;
   fixed=method=="fixed"; dn(fixed)=cfg.threshold_fixed_dn+r.variants.delta_DN(fixed);
   base=g.threshold_offset_dn; if strcmp(g.threshold_method,'fixed'), base=g.threshold_fixed_dn; end
   b=find(method==string(g.threshold_method)&dn==base);
   assert(isscalar(b),'缺少唯一的原候选');
   idx=find(P.fov==f); np=numel(idx);
   assert(isequal(P.id(idx),r.reference.id),'参考图案顺序不符');
   raw=q.frames(q.frames.fov==f,:);
   assert(isequaln(reshape(r.centers(:,:,:,b,:),[],2),[raw.u raw.v])&& ...
    isequal(reshape(complete_study_mask(r,b),[],1),raw.ok),'候选与原测量逐帧数据不一致');
   assert(numel(method)>1,'只有原候选，无可用对照');
   rows=table();
   for j=setdiff(1:numel(method),b)
    geom=complete_study_mask(r,j); W=nan(np,16);
    for a=1:np
     i=idx(a); mask=keep(:,:,i)&reshape(geom(a,order,:),nz,nf);
     x=reshape(r.centers(a,order,:,j,1),nz,nf); y=reshape(r.centers(a,order,:,j,2),nz,nf);
     u=U(:,:,i); v=V(:,:,i); u(~mask)=NaN; v(~mask)=NaN; x(~mask)=NaN; y(~mask)=NaN;
     n=sum(mask,2); valid=n>=nmin;
     A=[mean(u,2,'omitnan') mean(v,2,'omitnan')]*g.R';
     B=[mean(x,2,'omitnan') mean(y,2,'omitnan')]*g.R';
     A(~valid,:)=NaN; B(~valid,:)=NaN;
     m=trajectory_fit(z,A,p); t=trajectory_fit(z,B,p); diffFit=trajectory_fit(z,B-A,p);
     delta=t(8:9)-m(8:9);
     W(a,:)=[m(1:3) sum(n(valid)) m(4) t(4) diffFit(4) m(6:7) t(6:7) ...
      norm(t(6:7)-m(6:7)) delta norm(delta) nnz(keep(:,:,i)&~mask)];
    end
    h=P(idx,{'fov','id','type','ok'});
    h.base_method=repmat(method(b),np,1); h.base_dn=repmat(base,np,1);
    h.method=repmat(method(j),np,1); h.dn=repmat(dn(j),np,1);
    h.same_method=h.base_method==h.method; h.median_px=repmat(g.denoise_median_size,np,1);
    rows=[rows;[h array2table(W,'VariableNames',{'n_z','z_min_mm','z_max_mm','paired_frames', ...
     'base_rms_px','trial_rms_px','delta_rms_px','base_cx','base_cy','trial_cx','trial_cy', ...
     'delta_c_norm','delta_tx_mrad','delta_ty_mrad','delta_theta_mrad','lost_frames'})]];
   end
   H=[H;rows]; count=nnz(isfinite(rows.delta_rms_px)); trials=numel(method)-1;
   state="已核对原候选"; if count==0, state="共同有效层不足"; end
  catch err
   state="未计算  "+string(err.message);
   warning('trajectory:cache','F%d %s',f,char(state));
  end
 end
 C=[C;table(f,state,trials,count,path,'VariableNames',{'fov','status','alternatives','valid_comparisons','study_path'})];
end
end
