function results=run_measurement(folder,c,internal_output)
% One stack per FOV, exact filename X_<stage coordinate>.tif.
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1 || isempty(folder), folder=uigetdir; if isequal(folder,0), results=[]; return; end; end
if nargin<2, c=cfg_measurement(); end
if strcmp(c.method,'compare'), results=compare_measurement(folder,c); return; end
defaults=cfg_measurement();
for name=fieldnames(defaults)'
 key=name{1}; if ~isfield(c,key), c.(key)=defaults.(key); end
end
assert(any(strcmp(c.input_mode,{'gray','mask'})),'Invalid input mode');
if strcmp(c.input_mode,'mask'), assert(any(strcmp(c.method,{'binary','outer'})),'Mask mode supports binary and outer only'); end
assert(numel(unique(c.z_mm))==numel(c.z_mm) && any(c.z_mm==0),'Invalid Z positions');
assert(norm(c.R'*c.R-eye(2),'fro')<1e-8,'R must be orthogonal');
if strcmp(c.method,'edge')
 addpath(genpath(fullfile(here,'..','solve')));
 base=cfg_default(); base.p_um_per_pix=c.pixel_um; base.NA_img_dimless=c.NA;
 base.qc_saturation_DN=65535; base.fit_min_rings_required=4;
elseif ~any(strcmp(c.method,{'centroid','binary','outer'})), error('Unknown method'); end
if nargin<3 || isempty(internal_output)
 out=create_measurement_output(folder,c);
else
 out=internal_output;
 assert(~exist(out,'file') && ~isfolder(out),'Output directory already exists');
 [ok,msg]=mkdir(out); assert(ok,msg);
end
fprintf('Measurement output: %s\n',out);
F=table(); Z=table(); T=table(); C=table();
for f=1:numel(c.x_mm)
 path=fullfile(folder,sprintf('X_%g.tif',c.x_mm(f))); info=imfinfo(path);
 nz=numel(c.z_mm); nf=c.nframe;
 assert(numel(info)==nz*nf,'Wrong frame count: %s',path);
 if strcmp(c.input_mode,'mask')
  assert(all(ismember([info.BitDepth],[1 8 16])),'Expected binary grayscale TIFF');
 else, assert(all([info.BitDepth]==16),'Expected 16-bit grayscale TIFF'); end
 H=info(1).Height; W=info(1).Width;
 assert(all([info.Height]==H & [info.Width]==W),'Inconsistent dimensions');
 ref=zeros(H,W); iz=find(c.z_mm==0,1);
 for k=(iz-1)*nf+(1:nf)
  im=imread(path,k,'Info',info);
  if strcmp(c.input_mode,'mask'), im=read_binary_mask(im,c); end
  ref=ref+double(im)/nf;
 end
 if isfield(c,'fixed_patterns') && numel(c.fixed_patterns)>=f
  P=c.fixed_patterns{f};
 else
  P=detect_patterns(ref,c); P.id=(1:height(P))';
 end
 fdir=fullfile(out,'FOVs',measurement_fov_name(f,c.x_mm(f))); mkdir(fdir);
 if ~isempty(c.centroid_margin_px) && strcmp(c.method,'centroid'), P.margin(:)=c.centroid_margin_px; end
 if c.review || c.export_overlay
  fig=figure('Visible','off'); if c.review, set(fig,'Visible','on'); end
  if strcmp(c.input_mode,'mask'), imshow(1-ref,[]); else, imshow(ref,[]); end; hold on;
  for p=1:height(P)
   % Green: full integration aperture; yellow: detected complete disk but aperture too close to edge.
   d=min([P.u(p)-0.5,W+0.5-P.u(p),P.v(p)-0.5,H+0.5-P.v(p)]);
   needed=P.r(p)+P.margin(p);
   if strcmp(c.method,'edge'), needed=ceil(needed+6)+0.5; end
   color='g'; if d<needed, color='y'; end
   viscircles([P.u(p),P.v(p)],P.r(p),'Color',color);
   text(P.u(p),P.v(p),num2str(P.id(p)),'Color','r');
  end
  if c.review
   drawnow; answ=input('IDs to exclude (e.g. [1 3], empty keeps all): ');
   if ~isempty(answ), P(unique(answ),:)=[]; end
  end
  if c.export_overlay, saveas(fig,fullfile(fdir,'Pattern_Detection.png')); end
  close(fig);
 end
 detected{f}=P; %#ok<AGROW>
 n=height(P); U=nan(n,nz,nf); V=U;
 stackfile=fullfile(fdir,'Annotated_Stack.tif');
 if c.export_fit_plots || c.export_centroid_trajectory, mkdir(fullfile(fdir,'Pattern_Diagnostics')); end
 if c.export_annotated_stack
  % Fixed display scaling for all pages; raw data remain unchanged.
  limits=stretchlim(uint16(ref),[0.005 0.995])*65535;
  if limits(2)<=limits(1), limits=[0;65535]; end
  assert(double(H)*double(W)*3*nz*nf<3.8e9,'Annotated TIFF too large for classic TIFF; disable export or process smaller stacks');
 end
 for z=1:nz
  for k=1:nf
   I=imread(path,(z-1)*nf+k,'Info',info);
   if strcmp(c.input_mode,'mask'), mask=read_binary_mask(I,c); end
   for p=1:n
    radius_px=NaN; circle_rms_px=NaN; arc_deg=NaN;
    if strcmp(c.input_mode,'mask')
     [uv,ok,why,radius_px,circle_rms_px,arc_deg]=fit_mask_center(mask,P.u(p),P.v(p),P.r(p),c,c.method);
    elseif strcmp(c.method,'binary')
     [uv,ok,why]=fit_binary_centroid(I,P.u(p),P.v(p),P.r(p),P.margin(p),c);
    elseif strcmp(c.method,'outer')
     [uv,ok,why]=fit_outer_circle(I,P.u(p),P.v(p),P.r(p),c);
    elseif strcmp(c.method,'centroid')
     [uv,ok,why]=fit_gray_centroid(I,P.u(p),P.v(p),P.r(p),P.margin(p),c);
    else
     a=ceil(P.r(p)+P.margin(p)+6); xx=round(P.u(p))+(-a:a); yy=round(P.v(p))+(-a:a);
     b=base; b.fit_window_pix=2*a+1; b.sensor_width_pix=numel(xx); b.sensor_height_pix=numel(yy);
     b.sensor_center_u_pix=a+1; b.sensor_center_v_pix=a+1; b.feature_mask_margin_pix=ceil(P.margin(p));
     try
      if min(xx)<1 || max(xx)>W || min(yy)<1 || max(yy)>H
       error('measurement:edgeBoundary','Edge fitting requires complete ROI');
      end
      q=fit_feature_center(double(I(yy,xx)),P.u(p)-xx(1)+1,P.v(p)-yy(1)+1,build_feature_spec(char(P.type(p)),b),b,c.z_mm(z));
      uv=[q.u_c_pix+xx(1)-1,q.v_c_pix+yy(1)-1]; ok=q.qc_pass && all(isfinite(uv)); why=q.qc_reason;
     catch ME, uv=[NaN NaN]; ok=false; why=ME.identifier; end
    end
    if ok, U(p,z,k)=uv(1); V(p,z,k)=uv(2); end
    F=[F;table(f,P.id(p),c.z_mm(z),k,uv(1),uv(2),ok,string(why),radius_px,circle_rms_px,arc_deg,'VariableNames',{'fov','id','z','frame','u','v','ok','reason','radius_px','circle_rms_px','arc_deg'})];
   end
   if c.export_annotated_stack
    if strcmp(c.input_mode,'mask'), rgb=render_centroid_overlay(uint16(~mask)*65535,P,U(:,z,k),V(:,z,k),[0 65535]);
    else, rgb=render_centroid_overlay(I,P,U(:,z,k),V(:,z,k),limits); end
    if z==1 && k==1, imwrite(rgb,stackfile,'Compression','lzw');
    else, imwrite(rgb,stackfile,'WriteMode','append','Compression','lzw'); end
   end
  end
 end
 for p=1:n
  m=nan(nz,2); sd=m;
  for z=1:nz
   a=[reshape(U(p,z,:),[],1),reshape(V(p,z,:),[],1)]; a=a(all(isfinite(a),2),:);
   nk=size(a,1);
   if nk>=c.min_frames, m(z,:)=mean(a,1); sd(z,:)=std(a,0,1); end
   Z=[Z;table(f,P.id(p),c.z_mm(z),nk,m(z,1),m(z,2),sd(z,1),sd(z,2),'VariableNames',{'fov','id','z','n','u','v','sd_u','sd_v'})];
  end
  good=all(isfinite(m),2); theta=[NaN NaN]; rms=theta; ur=theta; ok=false;
  if nnz(good)>=max(3,c.min_z)
   zz=c.z_mm(good)'; A=[ones(numel(zz),1),zz]; B=A\m(good,:); E=m(good,:)-A*B;
   rms=sqrt(mean(E.^2,1)); slope=(c.R*B(2,:)')';
   theta=1000*atan(c.pixel_um/1000*slope);
   ur=sqrt(sum(E.^2,1)/(numel(zz)-2)/sum((zz-mean(zz)).^2))*c.pixel_um;
   ok=all(rms<=c.max_resid_px) && all(all(sd(good,:)<=c.max_frame_sd_px));
  end
  if c.export_fit_plots || c.export_centroid_trajectory
   export_centroid_diagnostics(fullfile(fdir,'Pattern_Diagnostics'),P.id(p),c,squeeze(U(p,:,:)),squeeze(V(p,:,:)),m,sd,theta,rms,ok);
  end
  origin=[(W+1)/2;(H+1)/2];
  if ~isempty(c.crop_y_start_px)
   row=c.crop_y_start_px(min(f,numel(c.crop_y_start_px)));
   origin(2)=(c.sensor_size_px(2)+1)/2-row+1;
  end
  xy=[c.x_mm(f);0]+c.R*([P.u(p);P.v(p)]-origin)*c.pixel_um/1000;
  T=[T;table(f,P.id(p),P.type(p),xy(1),xy(2),theta(1),theta(2),rms(1),rms(2),ur(1),ur(2),nnz(good),ok,max(sd(:,1),[],'omitnan'),max(sd(:,2),[],'omitnan'),'VariableNames',{'fov','id','type','x','y','tx','ty','rms_u','rms_v','u_random_sensor_x','u_random_sensor_y','nz','ok','max_sd_u','max_sd_v'})];
 end
 extent=abs(c.R)*[W;H]*c.pixel_um/2000;
 offset=[0;0]; row=NaN;
 if ~isempty(c.crop_y_start_px)
  assert(isscalar(c.crop_y_start_px)||numel(c.crop_y_start_px)==numel(c.x_mm),'crop_y_start_px must be scalar or one per FOV');
  row=c.crop_y_start_px(min(f,numel(c.crop_y_start_px)));
  assert(isfinite(row)&&row==fix(row)&&row>=1&&row+H-1<=c.sensor_size_px(2),'Invalid Y crop');
  offset=c.R*[0;row-1+(H+1)/2-(c.sensor_size_px(2)+1)/2]*c.pixel_um/1000;
 end
 C=[C;table(f,c.x_mm(f)+offset(1)-extent(1),c.x_mm(f)+offset(1)+extent(1),offset(2)-extent(2),offset(2)+extent(2),n,c.x_mm(f),W,H,row,'VariableNames',{'fov','xmin','xmax','ymin','ymax','detected','stage_x_mm','width_px','height_px','crop_y_start_px'})];
end
assert(~isempty(T),'No patterns detected; inspect reference images and detection settings');
valid=T(T.ok,:);
if ~isempty(c.field_bounds_mm)
 b=c.field_bounds_mm; valid=valid(valid.x>=b(1)&valid.x<=b(2)&valid.y>=b(3)&valid.y<=b(4),:);
end
s=calc_relative_theta(valid); sorted=sortrows(C,'xmin'); gaps=sorted.xmin(2:end)-sorted.xmax(1:end-1);
results=struct('config',c,'frames',F,'zstats',Z,'patterns',T,'valid',valid,'coverage',C,'relative',s,'gaps_mm',gaps,'output',out,'detected',{detected});
save(fullfile(out,'results.mat'),'results');
if c.export_csv
 writetable(F,fullfile(out,'frames.csv')); writetable(Z,fullfile(out,'zstats.csv')); writetable(T,fullfile(out,'patterns.csv')); writetable(C,fullfile(out,'coverage.csv'));
end
summary=table(s.x,s.y,s.xy,height(valid),height(T),any(gaps>0),c.orientation_confirmed,'VariableNames',{'relative_x_mrad','relative_y_mrad','relative_2d_mrad','valid_count','detected_count','gap','orientation_confirmed'});
if c.export_excel
 xls=fullfile(out,'results.xlsx'); writetable(summary,xls,'Sheet','Summary'); writetable(T,xls,'Sheet','Patterns'); writetable(Z,xls,'Sheet','ZStats'); writetable(F,xls,'Sheet','Frames'); writetable(C,xls,'Sheet','Coverage');
 if ~isempty(s.pair), writetable(valid(s.pair,:),xls,'Sheet','WorstPair'); end
end
if c.export_csv, writetable(summary,fullfile(out,'summary.csv')); end
if ~isempty(valid)
 fig=figure('Visible','off'); scatter(valid.x,valid.tx,12,'filled'); hold on; scatter(valid.x,valid.ty,12,'filled'); xlabel('X (mm)'); ylabel('Tilt (mrad)'); legend('X','Y'); grid on; saveas(fig,fullfile(out,'tilt.png')); close(fig);
 fig=figure('Visible','off'); quiver(valid.x,valid.y,valid.tx-mean(valid.tx),valid.ty-mean(valid.ty)); axis equal; xlabel('X (mm)'); ylabel('Y (mm)'); title('Tilt relative to mean (auto-scaled)'); saveas(fig,fullfile(out,'vectors.png')); close(fig);
end
disp(summary); fprintf('Exploratory result only; no overlap correction or full uncertainty. Output: %s\n',out);
end
