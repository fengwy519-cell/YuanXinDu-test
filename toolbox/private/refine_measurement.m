function q=refine_measurement(q,c,out)
% Aggregate retained ESF frames, fit trajectories and save one single-field record.
assert(c.min_z>=3 && c.min_frames>=2,'Invalid QC settings');
F=q.frames; T=q.patterns; Z=table(); z=q.config.z_mm(:); [z,~]=sort(z); nz=numel(z);
F.stat_keep=false(height(F),1); F.stat_flag=false(height(F),1);
for name={'max_sd_u','max_sd_v','U_x_residual','U_y_residual','tx_before_z','ty_before_z','rms_u_before_z','rms_v_before_z','z_span_mm'}
 T.(name{1})=nan(height(T),1);
end
T.qc_reason=repmat("",height(T),1);
for i=1:height(T)
 fi=T.fov(i); id=T.id(i); m=nan(nz,2); sd=m; mr=m; sr=m; n=zeros(nz,1); nraw=n; nreject=n; status=repmat("",nz,1);
 for j=1:nz
  ix=find(F.fov==fi&F.id==id&F.z==z(j)); uv=[F.u(ix),F.v(ix)];
  geom=F.ok(ix)&all(isfinite(uv),2); nraw(j)=nnz(geom);
  if any(geom), mr(j,:)=mean(uv(geom,:),1); sr(j,:)=std(uv(geom,:),0,1); end
  flag=F.local_flag(ix); keep=geom&~flag;
  if nnz(flag)>floor(c.max_frame_reject_fraction*numel(ix)), keep(:)=false; end
  usable=nnz(keep)>=c.min_frames;
  F.stat_keep(ix)=keep; F.stat_flag(ix)=flag; n(j)=nnz(keep); nreject(j)=nnz(flag);
  if usable, m(j,:)=mean(uv(keep,:),1); sd(j,:)=std(uv(keep,:),0,1); status(j)="ok";
  elseif nnz(flag)>floor(c.max_frame_reject_fraction*numel(ix)), status(j)="excess_frame_outliers";
  else, status(j)="too_few_frames"; end
 end
 eligible=all(isfinite(m),2);
 r=refine_z_fit(z,m,eligible,c,q.config.pixel_um,q.config.R);
 if any(r.flag)
  protected=unique(F.z(F.fov==fi&F.common_z));
  if any(ismember(z(r.flag),protected))||nnz(r.score>1)>1
   r.used=eligible; r.after=r.before;
  end
 end
 use=r.used; nfit=nnz(use);
 T.tx_before_z(i)=r.before.theta(1); T.ty_before_z(i)=r.before.theta(2);
 T.rms_u_before_z(i)=r.before.rms(1); T.rms_v_before_z(i)=r.before.rms(2);
 T.tx(i)=r.after.theta(1); T.ty(i)=r.after.theta(2); T.rms_u(i)=r.after.rms(1); T.rms_v(i)=r.after.rms(2);
 T.u_random_sensor_x(i)=r.after.u_sensor(1); T.u_random_sensor_y(i)=r.after.u_sensor(2);
 T.U_x_residual(i)=r.after.U_global(1); T.U_y_residual(i)=r.after.U_global(2); T.nz(i)=nfit;
 if nfit>0, T.max_sd_u(i)=max(sd(use,1)); T.max_sd_v(i)=max(sd(use,2)); T.z_span_mm(i)=max(z(use))-min(z(use)); end
 T.ok(i)=nfit>=c.min_z&&all(r.after.rms<=c.max_resid_px)&&all(r.after.U_global<=c.max_residual_U_mrad)&&max(T.max_sd_u(i),T.max_sd_v(i))<=c.max_frame_sd_px;
 if nfit<c.min_z, T.qc_reason(i)="too_few_z";
 elseif ~all(r.after.rms<=c.max_resid_px), T.qc_reason(i)="rms";
 elseif ~all(r.after.U_global<=c.max_residual_U_mrad), T.qc_reason(i)="residual_U";
 elseif max(T.max_sd_u(i),T.max_sd_v(i))>c.max_frame_sd_px, T.qc_reason(i)="frame_sd";
 else, T.qc_reason(i)="ok"; end
 Z=[Z;table(repmat(fi,nz,1),repmat(id,nz,1),z,n,m(:,1),m(:,2),sd(:,1),sd(:,2),nraw,mr(:,1),mr(:,2),sr(:,1),sr(:,2),nreject,status,r.flag,r.score,use,r.before.resid(:,1),r.before.resid(:,2),r.after.resid(:,1),r.after.resid(:,2),'VariableNames',{'fov','id','z','n','u','v','sd_u','sd_v','n_raw','u_raw','v_raw','sd_u_raw','sd_v_raw','n_flagged','frame_status','z_flag','z_score','fit_used','resid_u_before','resid_v_before','resid_u_after','resid_v_after'})];
end
q.frames=F; q.zstats=Z; q.patterns=T; q.refine_config=c;
q.config.min_frames=c.min_frames; q.config.min_z=c.min_z;
q.valid=T(T.ok,:);
if ~isempty(q.config.field_bounds_mm)
 b=q.config.field_bounds_mm; q.valid=q.valid(q.valid.x>=b(1)&q.valid.x<=b(2)&q.valid.y>=b(3)&q.valid.y<=b(4),:);
end
q.relative=calc_relative_theta(q.valid);
assert(isfolder(out)&&~isfile(fullfile(out,'results.mat')),'Invalid or occupied output directory');
csvdir=fullfile(out,'Tables'); mkdir(csvdir);
q.output=out;
q=single_fov_summary(q,c); T=q.patterns;
results=q; save(fullfile(out,'results.mat'),'results','-v7.3');
writetable(T,fullfile(csvdir,'patterns.csv')); writetable(Z,fullfile(csvdir,'zstats.csv')); writetable(F,fullfile(csvdir,'frames.csv'));
fprintf('Refined: %d/%d valid, output %s\n',height(q.valid),height(T),out);
end
