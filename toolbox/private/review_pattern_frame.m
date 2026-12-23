function v=review_pattern_frame(q,t,iz,k,file,info)
% Apply production preprocessing to the WHOLE page before displaying the ROI.
c=q.config; f=t.fov;
if nargin<6, info=imfinfo(file); end
C=q.coverage(q.coverage.fov==f,:);
assert(numel(info)==numel(c.z_mm)*c.nframe&&info(1).Width==C.width_px&& ...
 info(1).Height==C.height_px&&info(1).BitDepth==16,'TIFF 页数、尺寸或位深不匹配');
page=(iz-1)*c.nframe+k;
I=imread(file,page,'Info',info);
F=q.frames; z=c.z_mm(iz);
row=F(F.fov==f&F.id==t.id&F.z==z&F.frame==k,:);
assert(height(row)==1,'缺少对应的帧记录');
direct=strcmp(c.method,'esf');
if direct
 J=esf_grayscale(I,c);
 seed=[t.u_ref t.v_ref]; source="fixed"; % V1.1 records
 if isfield(c,'esf_seed_mode')&&strcmp(c.esf_seed_mode,'frame_outer')
  assert(all(ismember({'seed_u','seed_v','seed_source'},row.Properties.VariableNames)), ...
   '缺少逐帧 ESF 采样初值，请检查单场记录');
  seed=[row.seed_u row.seed_v]; source=row.seed_source;
  assert(all(isfinite(seed)),'ESF 采样初值无效');
 end
 [center,~,rad,d]=esf_recenter(J,seed,t.radius_px,c);
 if ismember('esf_status',row.Properties.VariableNames)
  assert(d.status==row.esf_status&&d.passes==row.esf_passes,'ESF 迭代状态与存档不符');
 end
 uv=center(1:2); rms=center(3); ok=all(isfinite(center));
 why=char(d.status); if ok, why='ok'; end
else
 [B,dn]=binarize_raw_frame(I,c);
 [uv,ok,why,rad,rms]=fit_mask_center(B,t.u_ref,t.v_ref,t.radius_px,c,'outer');
end
% Catch moved/replaced TIFF files even when dimensions agree.
if row.ok
 assert(ok&&hypot(uv(1)-row.u,uv(2)-row.v)<1e-4&&abs(rms-row.circle_rms_px)<1e-4, ...
  '当前帧复算圆心或残差与测量记录不符，请核对原图路径及版本');
end
Z=q.zstats; fit=Z.fit_used(Z.fov==f&Z.id==t.id&Z.z==z);
a=ceil(max(2*t.radius_px,t.radius_px*c.mask_radius_ratio(2)+c.max_shift_px+5));
x=max(1,round(t.u_ref)-a):min(size(I,2),round(t.u_ref)+a);
y=max(1,round(t.v_ref)-a):min(size(I,1),round(t.v_ref)+a);
v=struct('raw',I(y,x),'x',x,'y',y,'page',page,'direct',direct, ...
 'uv',uv,'radius',rad,'ok',ok,'rms',rms,'reason',why,'stored_ok',row.ok, ...
 'kept',row.stat_keep,'fit',any(fit));
if direct
 v.diagnostics=d; v.gray=J(y,x); v.seed=seed; v.seed_source=source;
else
 v.mask=B(y,x); v.threshold=dn;
end
end
