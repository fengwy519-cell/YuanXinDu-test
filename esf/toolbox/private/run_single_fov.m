function results=run_single_fov(file,c)
% V0.7.3. Solve each field independently from frozen Outer studies.
results=[];
if nargin<1||isempty(file)
 [name,root]=uigetfile('center_quality.mat','Select recommended center_quality.mat');
 if isequal(name,0), return; end
 file=fullfile(root,name);
end
if nargin<2, c=cfg_single_fov(); end
root=fileparts(char(file)); if isempty(root), root=pwd; end
b=load(file,'a'); a=b.a; cfg=a.recommended_cfg;
assert(~isempty(cfg)&&strcmp(cfg.method,'outer'),'No recommended Outer candidate. Re-rank complete circles.');
if isfield(a,'study_paths')
 paths=a.study_paths;
else
 path=fullfile(root,'study_manifest.mat');
 if ~isfile(path), path=fullfile(fileparts(root),'study_manifest.mat'); end
 assert(isfile(path),'Missing study manifest. Re-run rank_center_quality.');
 b=load(path,'studies'); paths=b.studies;
end
paths=resolve_outer_studies(paths,root);
assert(numel(paths)==numel(cfg.x_mm)&&numel(unique(cfg.x_mm))==numel(paths),'Check FOV count and positions');
assert(cfg.pixel_um>0&&norm(cfg.R'*cfg.R-eye(2),'fro')<1e-8,'Invalid scale or axes');
z=cfg.z_mm(:); nz=numel(z); nf=cfg.nframe;
assert(all(isfinite(z))&&numel(unique(z))==nz&&nz>=c.min_z,'Invalid Z sampling');
if isempty(c.min_frames), c.min_frames=ceil(.8*nf); end
assert(c.min_frames<=nf&&c.min_patterns>=3&&c.common_fraction>.5&&c.common_fraction<=1,'Invalid joint QC');
F=table(); T=table(); C=table(); D=cell(size(paths)); rawFiles=cell(size(paths));
for f=1:numel(paths)
 b=load(paths{f},'r'); r=b.r; h=r.config; P=r.reference;
 if isfield(r,'source_file'), rawFiles{f}=r.source_file; end
 np=height(P);
 assert(np>0&&numel(unique(P.id))==np,'Missing or duplicate reference IDs');
 assert(h.x_mm(1)==cfg.x_mm(f)&&isequal(h.z_mm(:),z)&&h.nframe==nf&&h.pixel_um==cfg.pixel_um&&isequal(h.R,cfg.R),'Acquisition mismatch in FOV %d',f);
 assert(h.denoise_median_size==cfg.denoise_median_size&&h.threshold_hist_bins==cfg.threshold_hist_bins,'Preprocessing mismatch');
 method=string(cfg.threshold_method); V=r.variants;
 if method=="fixed", delta=cfg.threshold_fixed_dn-h.threshold_fixed_dn;
 else, delta=cfg.threshold_offset_dn-h.threshold_offset_dn; end
 j=find(string(V.threshold_method)==method & V.delta_DN==delta);
 assert(isscalar(j)&&method==string(a.best_candidate.threshold_method),'Missing or ambiguous variant');
 if method=="fixed", dn=cfg.threshold_fixed_dn; else, dn=cfg.threshold_offset_dn; end
 assert(dn==a.best_candidate.configured_DN,'Recommended DN mismatch');
 if isfield(a,'pattern_details')
  t=a.pattern_details; t=t(t.fov==f&t.candidate==a.best_candidate.candidate,:);
  assert(isequal(t.id,P.id)&&isequal(t.u_ref,P.u)&&isequal(t.v_ref,P.v),'Reference mismatch');
 end
 ok=complete_study_mask(r,j); D{f}=P;
 H=r.image_size(1); W=r.image_size(2); scale=cfg.pixel_um/1000;
 xy=[cfg.x_mm(f);0]+scale*cfg.R*[P.u'-(W+1)/2;P.v'-(H+1)/2];
 C=[C;table(f,cfg.x_mm(f),W,H,'VariableNames',{'fov','stage_x_mm','width_px','height_px'})];
 t=table(repmat(f,np,1),P.id,string(P.type),xy(1,:)',xy(2,:)','VariableNames',{'fov','id','type','x','y'});
 for key={'tx','ty','rms_u','rms_v','u_random_sensor_x','u_random_sensor_y','nz'}, t.(key{1})=nan(np,1); end
 t.ok=false(np,1); T=[T;t];
 [ip,iz,k]=ndgrid(1:np,1:nz,1:nf);
 u=r.centers(:,:,:,j,1); v=r.centers(:,:,:,j,2); e=r.circle_rms(:,:,:,j);
 g=table(repmat(f,numel(k),1),P.id(ip(:)),z(iz(:)),k(:),u(:),v(:),ok(:),e(:), ...
 'VariableNames',{'fov','id','z','frame','u','v','ok','circle_rms_px'});
 g=joint_frame_qc(g,np,z,nf,c,cfg);
 F=[F;g];
end
q.config=cfg; q.frames=F; q.patterns=T; q.coverage=C; q.detected=D;
q.output=root; q.study_paths=paths; q.raw_files=rawFiles; q.selection_file=file; q.single_fov_version='0.7.3';
out=measurement_run_dir(measurement_project_root(root),'02_SingleFOV','Run');
results=refine_measurement(q,c,[],out);
end