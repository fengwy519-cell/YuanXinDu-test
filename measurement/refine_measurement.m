function q=refine_measurement(source,c,focus,out_override)
% Recompute QC from saved frame centroids, without reading image data.
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1||isempty(source), [f,p]=uigetfile('*.mat','Select results.mat or comparison.mat'); if isequal(f,0), q=[]; return; end; source=fullfile(p,f); end
if nargin<2, c=cfg_refine_measurement(); end
d=cfg_refine_measurement(); for k=fieldnames(d)', if ~isfield(c,k{1}), c.(k{1})=d.(k{1}); end; end
if isstruct(source), q=source; root=q.output; else, a=load(source,'results'); q=a.results; root=fileparts(char(source)); end
if isfield(q,'runs'), ix=find(q.summary.method==string(c.method)); assert(numel(ix)==1,'Select one method'); q=q.runs{ix}; end
if isfield(q,'single_fov_version')&&isfield(q,'single_fov')
 error('Re-run run_single_fov on center_quality.mat to recompute joint flags.');
end
if nargin<3||isempty(focus), if isfield(q,'focus'), focus=q.focus; else, focus=table(); end; end
if isempty(c.min_frames), c.min_frames=ceil(.8*q.config.nframe); end
assert(c.min_z>=3 && c.min_frames>=2 && c.focus_window_n>=c.min_z,'Invalid QC settings');
F=q.frames; T=q.patterns; Z=table(); z=q.config.z_mm(:); [z,~]=sort(z); nz=numel(z);
F.stat_keep=false(height(F),1); F.stat_flag=false(height(F),1);
for name={'max_sd_u','max_sd_v','U_x_residual','U_y_residual','tx_before_z','ty_before_z','rms_u_before_z','rms_v_before_z','z_span_mm','focus_z_mm'}
 T.(name{1})=nan(height(T),1);
end
T.qc_reason=repmat("",height(T),1); T.focus_used=false(height(T),1);
for i=1:height(T)
 fi=T.fov(i); id=T.id(i); m=nan(nz,2); sd=m; mr=m; sr=m; n=zeros(nz,1); nraw=n; nreject=n; status=repmat("",nz,1);
 for j=1:nz
  ix=find(F.fov==fi&F.id==id&F.z==z(j)); uv=[F.u(ix),F.v(ix)];
  geom=F.ok(ix)&all(isfinite(uv),2); nraw(j)=nnz(geom);
  if any(geom), mr(j,:)=mean(uv(geom,:),1); sr(j,:)=std(uv(geom,:),0,1); end
  if isfield(q,'single_fov_version')
   flag=F.local_flag(ix); keep=geom&~flag;
   if nnz(flag)>floor(c.max_frame_reject_fraction*numel(ix)), keep(:)=false; end
   usable=nnz(keep)>=c.min_frames;
  else
   [keep,flag,usable]=refine_frame_group(uv,geom,c);
  end
  F.stat_keep(ix)=keep; F.stat_flag(ix)=flag; n(j)=nnz(keep); nreject(j)=nnz(flag);
  if usable, m(j,:)=mean(uv(keep,:),1); sd(j,:)=std(uv(keep,:),0,1); status(j)="ok";
  elseif nnz(flag)>floor(c.max_frame_reject_fraction*numel(ix)), status(j)="excess_frame_outliers";
  else, status(j)="too_few_frames"; end
 end
 eligible=all(isfinite(m),2); window=true(nz,1);
 if ~isempty(focus)
  ff=focus(focus.fov==fi&focus.id==id,:);
  if height(ff)==1
   T.focus_z_mm(i)=ff.focus_z_mm;
   if ff.status=="interior_peak"&&isfinite(ff.focus_z_mm)
    [~,order]=sort(abs(z-ff.focus_z_mm)); window(:)=false; window(order(1:min(nz,c.focus_window_n)))=true; T.focus_used(i)=true;
   end
  end
 end
 eligible=eligible&window;
 r=refine_z_fit(z,m,eligible,c,q.config.pixel_um,q.config.R);
 if isfield(q,'single_fov_version')&&any(r.flag)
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
 Z=[Z;table(repmat(fi,nz,1),repmat(id,nz,1),z,n,m(:,1),m(:,2),sd(:,1),sd(:,2),nraw,mr(:,1),mr(:,2),sr(:,1),sr(:,2),nreject,status,window,r.flag,r.score,use,r.before.resid(:,1),r.before.resid(:,2),r.after.resid(:,1),r.after.resid(:,2),'VariableNames',{'fov','id','z','n','u','v','sd_u','sd_v','n_raw','u_raw','v_raw','sd_u_raw','sd_v_raw','n_flagged','frame_status','in_focus_window','z_flag','z_score','fit_used','resid_u_before','resid_v_before','resid_u_after','resid_v_after'})];
end
q.frames=F; q.zstats=Z; q.patterns=T; q.focus=focus; q.refine_config=c;
q.config.min_frames=c.min_frames; q.config.min_z=c.min_z;
q.valid=T(T.ok,:);
if ~isempty(q.config.field_bounds_mm)
 b=q.config.field_bounds_mm; q.valid=q.valid(q.valid.x>=b(1)&q.valid.x<=b(2)&q.valid.y>=b(3)&q.valid.y<=b(4),:);
end
q.relative=calc_relative_theta(q.valid);
flat=nargin>=4&&~isempty(out_override);
if flat
 out=char(out_override); assert(isfolder(out)&&~isfile(fullfile(out,'results.mat')),'Output must exist and contain no final results.mat');
 csvdir=fullfile(out,'Tables'); if ~isfolder(csvdir), mkdir(csvdir); end
else
 stem=fullfile(root,['Refined_' datestr(now,'yyyymmdd_HHMMSS')]); out=stem; k=1; while isfolder(out), out=sprintf('%s_%02d',stem,k); k=k+1; end; mkdir(out); csvdir=out;
end
q.output=out;
if isfield(q,'single_fov_version')
 q=single_fov_summary(q,c); T=q.patterns;
end
results=q; save(fullfile(out,'results.mat'),'results','-v7.3');
writetable(T,fullfile(csvdir,'patterns.csv')); writetable(Z,fullfile(csvdir,'zstats.csv')); writetable(F,fullfile(csvdir,'frames.csv'));
if ~isempty(focus), writetable(focus,fullfile(csvdir,'focus.csv')); end
if c.export_excel
 x=fullfile(out,'refined.xlsx'); writetable(T,x,'Sheet','Patterns'); writetable(Z,x,'Sheet','ZStats');
 if height(F)<1048576, writetable(F,x,'Sheet','Frames'); end
 if ~isempty(focus), writetable(focus,x,'Sheet','Focus'); end
end
if c.export_plots
 for i=1:height(T)
  a=Z(Z.fov==T.fov(i)&Z.id==T.id(i),:); fig=figure('Visible','off','Color','w','Position',[60 60 980 680]); measurement_plot_style(fig);
  for k=1:2
   subplot(2,1,k); hold on; grid on;
   if k==1, v=a.u; raw=a.u_raw; lab='U'; else, v=a.v; raw=a.v_raw; lab='V'; end
   origin=median(v,'omitnan'); if ~isfinite(origin), origin=0; end
   plot(a.z,raw-origin,'x','DisplayName','原始均值'); plot(a.z,v-origin,'o','DisplayName','筛选后均值');
   plot(a.z(a.z_flag),v(a.z_flag)-origin,'rs','DisplayName','异常候选点');
   use=a.fit_used; if nnz(use)>=3, b=polyfit(a.z(use),v(use)-origin,1); plot(a.z(use),polyval(b,a.z(use)),'-','DisplayName','线性拟合'); end
   title(sprintf('视场 %d 图案 %d 的 %s 方向圆心位移与线性拟合',T.fov(i),T.id(i),lab));
   ylabel([lab ' 方向相对位移 (px)']); xlabel('平台位置 Z (mm)'); legend('Location','best');
  end
  if flat
   fd=fullfile(out,'FOVs',measurement_fov_name(T.fov(i),q.config.x_mm(T.fov(i))),'Fits'); if ~isfolder(fd), mkdir(fd); end
   export_measurement_png(fig,fullfile(fd,sprintf('Pattern_%03d_Fit.png',T.id(i))));
  else, export_measurement_png(fig,fullfile(out,sprintf('FOV%02d_P%03d_Fit.png',T.fov(i),T.id(i)))); end
  close(fig);
 end
end
fprintf('Refined: %d/%d valid, output %s\n',height(q.valid),height(T),out);
end
