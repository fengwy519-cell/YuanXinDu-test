function toolbox_selftest()
% Synthetic tests only. No external data or path changes.
check_scan();
check_esf();
check_seed_fallback();
check_recenter();
check_esf_scan();
test_legacy_preprocessing();
test_measurement_layout();
test_review_image_paths();
test_review_pattern_frame();
test_single_fov();
check_fusion();
disp('相对远心度工具箱自检通过');
end

function check_esf()
[x,y]=meshgrid(-100:100); r=hypot(x-.35,y+.25);
I=uint16(1000+(20000+3000*y./max(1,r)).*.5.*(1+erf((r-50)/sqrt(8))));
[c,w]=locator_frame(I,[101 101],50);
assert(hypot(c(1)-101.35,c(2)-100.75)<.14&&all(isfinite(w)));
assert(all(isnan(locator_frame(zeros(size(I),'uint16'),[101 101],50))));
t=table([0;3;1],[0;4;1],'VariableNames',{'tx','ty'});
s=calc_relative_theta(t);
assert(s.xy==2.5&&isequal(s.pair,[1 2]));
assert(abs(locator_focus((-2:2)',2+((-2:2)'-.1).^2)-.1)<1e-9);
end

function check_scan()
v={'-2 -1.5 -1 -0.5 0 0.5 1 1.5 2','10','6.5','-1 1',''};
c=scan_settings_from_text(v);
assert(isequal(c.z_mm,-2:.5:2)&&c.nframe==10&&c.min_frames==8&&isequal(c.R,diag([-1 1])));
v{1}='2.5 2 1.5 1 0.5 0 -0.5 -1 -1.5 -2 -2.5'; v{2}='30';
c=scan_settings_from_text(v); assert(isequal(c.z_mm,2.5:-.5:-2.5)&&c.min_frames==24);
cases={1,'1 2 3 4 5 6 7';1,'0 0 1 2 3 4 5';1,'-2:.5:2';2,'2.5';3,'NaN';4,'1 0'};
for i=1:size(cases,1)
 a=v; a{cases{i,1}}=cases{i,2}; rejected=false;
 try, scan_settings_from_text(a); catch, rejected=true; end
 assert(rejected);
end
v{2}='20'; c=scan_settings_from_text(v);
assert(numel(c.z_mm)*c.nframe==220&&c.min_frames==16);
v{6}='5'; c=scan_settings_from_text(v); assert(c.denoise_median_size==5);
v{6}='2'; rejected=false;
try, scan_settings_from_text(v); catch, rejected=true; end
assert(rejected);
folder=tempname; mkdir(folder); cleanup=onCleanup(@()rmdir(folder,'s'));
for x=[-8.1 0 8.1]
 path=fullfile(folder,sprintf('X_%g.tif',x));
 for page=1:14
  imwrite(uint16(ones(8)*page),path,'WriteMode','append','Compression','none');
 end
end
c.z_mm=-3:3; c.nframe=2;
[~,x]=scan_files(folder,c);
assert(isequal(x,[8.1 0 -8.1]));
c.nframe=3; caught=false;
try, scan_files(folder,c); catch err, caught=contains(err.message,'Page count'); end
assert(caught);
end

function test_legacy_preprocessing()
c=cfg_raw_measurement(); c.threshold_method='isodata'; assert(c.denoise_median_size==1);
[X,Y]=meshgrid(1:200); r=hypot(X-100.3,Y-99.7);
I=uint16(10000+40000*min(1,max(0,(r-35)/10)));
[B,t,J]=binarize_raw_frame(I,c); assert(isequal(I,J)&&B(100,100)&&~B(1,1));
c.threshold_offset_dn=1000; [B2,t2]=binarize_raw_frame(I,c); assert(t2>t&&nnz(B2)>=nnz(B));
c.threshold_method='fixed'; c.threshold_fixed_dn=25000; [B3,t3]=binarize_raw_frame(I,c); assert(t3==25000&&isequal(B3,I<=25000));
[uv,ok]=fit_mask_center(B3,100.3,99.7,39,c,'outer'); assert(ok&&norm(uv-[100.3 99.7])<.2);
disp('Threshold core tests passed');
end

function test_measurement_layout()
root=tempname; mkdir(root); guard=onCleanup(@()rmdir(root,'s'));
[~,info]=fileattrib(root); root=info.Name;
stage=fullfile(root,'01_ImageOptimization'); mkdir(stage);
folder=fullfile(stage,'Studies','FOV01'); mkdir(folder);
file=fullfile(folder,'outer_study.mat'); marker=1; save(file,'marker');
rerank=fullfile(stage,'ReRank_01'); mkdir(rerank);
paths=resolve_outer_studies({'D:\old\Studies\FOV01\outer_study.mat'},rerank);
assert(strcmp(paths{1},file));
assert(strcmp(measurement_project_root(rerank),root));
a=measurement_run_dir(root,'02_SingleFOV','Run');
b=measurement_run_dir(root,'02_SingleFOV','Run');
assert(~strcmp(a,b)&&isfolder(a)&&isfolder(b));
assert(strcmp(measurement_project_root(a),root));
other=fullfile(root,'other','Studies','FOV01'); mkdir(other);
copyfile(file,fullfile(other,'outer_study.mat'));
delete(file); failed=false;
try, resolve_outer_studies({fullfile(other,'outer_study.mat')},stage);
catch err, failed=contains(err.message,'Missing local study'); end
assert(failed,'Must not mix in a stale external run');
end

function test_review_image_paths()
folder=tempname; mkdir(folder); cleanup=onCleanup(@()rmdir(folder,'s'));
root=fullfile(folder,'Results','project');
opt=fullfile(root,'01_ImageOptimization'); mkdir(opt);
src=fullfile(folder,'raw,图像'); mkdir(src);
q.config.x_mm=[4.5 -5.5 0 8 9];
names=arrayfun(@(x)sprintf('X_%g.tif',x),q.config.x_mm,'UniformOutput',false);
files=cellfun(@(n)fullfile(src,n),names,'UniformOutput',false);
for i=1:numel(names), imwrite(uint16(ones(2)),files{i}); end
local=fullfile(folder,names{1}); copyfile(files{1},local);
q.raw_files={files{1},files{2}};
csv=fullfile(opt,'FOV_Manifest.csv');
fid=fopen(csv,'wt','n','UTF-8');
fprintf(fid,'%s视场 编号,位置 X,原图路径,外圆结果\n',char(65279));
fprintf(fid,'3,0,"%s",study.mat\n',files{3});
fprintf(fid,'4,8,missing.tif,study.mat\n');
fprintf(fid,'5,9,"%s",study.mat\n',files{1});
fclose(fid);
d=fullfile(opt,'Studies','F4'); mkdir(d);
r.config.x_mm=8; r.source_file=files{4}; save(fullfile(d,'outer_study.mat'),'r');
q.study_paths={'','','',fullfile('old','Studies','F4','outer_study.mat')};
p=review_image_paths(q,root);
assert(strcmp(p{1},local)&&strcmp(p{2},files{2})&&strcmp(p{3},files{3}));
assert(strcmp(p{4},files{4})&&isempty(p{5}));
manual=review_image_paths(q,root,src); assert(isequal(manual,files(:)));
q=rmfield(q,'raw_files'); delete(csv);
p=review_image_paths(q,root); assert(strcmp(p{1},local)&&isempty(p{2})&&strcmp(p{4},files{4}));
end

function test_review_pattern_frame()
file=[tempname '.tif']; guard=onCleanup(@()delete(file));
c=cfg_raw_measurement(); c.method='outer'; c.z_mm=[-.5 0]; c.nframe=2; c.denoise_median_size=3;
c.threshold_method='otsu'; c.threshold_offset_dn=0;
[x,y]=meshgrid(1:256);
for j=1:4
 I=uint16(54000*ones(size(x))); I(hypot(x-127-j,y-128)<=25)=1200;
 I(128,128)=65000;
 imwrite(I,file,'WriteMode','append','Compression','none');
end
q.config=c;
q.coverage=table(1,256,256,'VariableNames',{'fov','width_px','height_px'});
t=table(1,1,128,128,25,'VariableNames',{'fov','id','u_ref','v_ref','radius_px'});
[B,dn]=binarize_raw_frame(I,c);
[uv,ok,~,~,rms]=fit_mask_center(B,128,128,25,c,'outer'); assert(ok);
q.frames=table(1,1,0,2,uv(1),uv(2),ok,rms,true,'VariableNames', ...
 {'fov','id','z','frame','u','v','ok','circle_rms_px','stat_keep'});
q.zstats=table(1,1,0,true,'VariableNames',{'fov','id','z','fit_used'});
v=review_pattern_frame(q,t,2,2,file);
assert(v.page==4&&v.fit&&v.kept&&v.ok&&v.threshold==dn);
assert(isequal(v.raw,I(v.y,v.x))&&isequal(v.mask,B(v.y,v.x)));
assert(v.raw(v.y==128,v.x==128)==65000&&v.mask(v.y==128,v.x==128));
q.frames.u=0; caught=false;
try, review_pattern_frame(q,t,2,2,file); catch err, caught=contains(err.message,'残差'); end
assert(caught);
end

function test_single_fov()
root=tempname; mkdir(root); cleanup=onCleanup(@()rmdir(root,'s'));
cfg=cfg_raw_measurement(); cfg.method='outer'; cfg.x_mm=[4 -6]; cfg.z_mm=-2:.5:2; cfg.nframe=10;
cfg.threshold_method='otsu'; cfg.threshold_offset_dn=100;
a.recommended_cfg=cfg;
a.best_candidate=table("otsu",100,'VariableNames',{'threshold_method','configured_DN'});
r.reference=table((1:4)',repmat("A1",4,1),(300:300:1200)',400*ones(4,1),30*ones(4,1), ...
 'VariableNames',{'id','type','u','v','r'});
r.image_size=[800 2048]; r.variants=table(["otsu";"otsu"],[0;100],'VariableNames',{'threshold_method','delta_DN'});
r.centers=nan(4,9,10,2,2); r.ok=true(4,9,10,2);
r.thresholds=20000*ones(9,10,2); r.circle_rms=.2*ones(4,9,10,2);
r.arc=360*ones(4,9,10,2); r.arc(1,1,1,2)=270;
r.motion_ok=false(9,10);
for f=1:2
 r.config=cfg; r.config.x_mm=cfg.x_mm(f); r.config.threshold_offset_dn=0;
 r.centers(:,:,:,2,1)=repmat(r.reference.u+(0:3)'*.1*cfg.z_mm,1,1,10);
 r.centers(:,:,:,2,2)=400;
 r.centers(:,5,3,2,1)=r.centers(:,5,3,2,1)+.15;
 r.centers(2,2,7,2,2)=401;
 if f==1
  r.centers(3,4,:,2,2)=400.4;
 else
  r.centers(:,4,:,2,2)=400.4;
 end
 studies{f}=fullfile(root,sprintf('study%d.mat',f)); save(studies{f},'r');
end
save(fullfile(root,'study_manifest.mat'),'studies');
file=fullfile(root,'center_quality.mat'); save(file,'a');
c=cfg_single_fov(); c.summary_plot=false;
q=run_single_fov(file,c); S=q.single_fov; Z=q.zstats;
assert(all(S.common_frames==1)&all(S.local_flags==1));
assert(all(S.common_z_count==[0;1]));
assert(all(q.frames.stat_keep(q.frames.common_frame)));
assert(nnz(~q.frames.ok)==2);
assert(~Z.fit_used(Z.fov==1&Z.id==3&Z.z==-.5));
assert(all(Z.fit_used(Z.fov==2&Z.z==-.5)));
d=pattern_quality_data(q,2,3);
assert(d.Z.common(4)&&d.Z.fit_used(4)&&d.Z.state(4)=="共同异常保留");
assert(d.nf==10&&d.nz==9&&d.F.in_fit(43));
assert(abs(S.rel_xy_mrad(1)-500*atan(.3*cfg.pixel_um/1000))<1e-8);
assert(S.U_pair_residual_k2_mrad(1)<1e-8&&isnan(q.relative.xy));
assert(isfile(fullfile(q.output,'Summary.csv'))&&isfile(fullfile(q.output,'results.mat')));
a.recommended_cfg=[]; save(file,'a'); failed=false;
try, run_single_fov(file,c); catch e, failed=contains(e.message,'No recommended'); end
assert(failed);
end

function check_fusion()

% Synthetic two FOVs, signed X mapping, known duplicate points and 0.04mm jitter.
c=cfg_cross_fov(); c.export_excel=false; c.export_plots=false;
q.config=cfg_raw_measurement(); q.config.z_mm=-2:.5:2; q.config.nframe=10; q.config.min_frames=8; q.config.x_mm=[4.5 -5.5]; q.config.R=c.R; q.config.method='outer';
p=.0065; W=2048; H=800; q.output=tempname; mkdir(q.output); guard=onCleanup(@()rmdir(q.output,'s'));
q.coverage=table((1:2)',repmat(W,2,1),repmat(H,2,1),'VariableNames',{'fov','width_px','height_px'});
Z=table(); xs={[0 1 5],[0 1 -8]};
for f=1:2
 x=xs{f}'; u=(W+1)/2+(q.config.x_mm(f)-x+(f-1)*.04)/p; v=repmat((H+1)/2,3,1);
 q.detected{f}=table(u,v,repmat(38,3,1),repmat("A2",3,1),(1:3)','VariableNames',{'u','v','r','type','id'});
 for k=1:3
  z=q.config.z_mm(:); m=numel(z); slope=-(.1*x(k)+2*(f==1))/6.5;
  Z=[Z;table(repmat(f,m,1),repmat(k,m,1),z,repmat(10,m,1),u(k)+slope*z,v(k)+0*z,repmat(.02,m,1),repmat(.02,m,1),'VariableNames',{'fov','id','z','n','u','v','sd_u','sd_v'})];
 end
end
Z.fit_used=Z.z~=0; q.zstats=Z;
q.single_fov_version='0.7.3'; q.refine_config=cfg_refine_measurement(); q.refine_config.min_frames=8;
base=run_cross_fov(q,c); q.patterns=base.observations;
q.patterns.review_z=false(height(q.patterns),1);
opt=cfg_field_fusion(); opt.plots=false;
r=run_field_fusion(q,opt);
assert(isempty(r.final_output)&&~isfolder(fullfile(q.output,'04_FinalResults')));
assert(fusion_review_allowed(r));

assert(~r.summary.ready&&isempty(r.fused)&&isnan(r.summary.relative_xy_mrad));
assert(all(isfinite(r.pair_zstats.delta_x_px))&&all(r.pairs.n_common_z==8));
assert(abs(r.edges.bias_x-2)<1e-4&&r.edges.usable);
opt.confirmed=true; r=run_field_fusion(q,opt,true);
assert(r.summary.ready&&height(r.fused)==4&&abs(r.summary.relative_xy_mrad-.65)<1e-4);
assert(r.report.summary.U_cond_k2_mrad<1e-8&&height(r.report.worst)==2);
assert(max(abs(sum(r.report.L,2)-1))<1e-10);
opt.confirmed=false; opt.bias.min_pairs_per_edge=3;
r=run_field_fusion(q,opt);
assert(~fusion_review_allowed(r)&&~r.summary.ready&&isempty(r.fused));
end

function check_recenter()
c=cfg_raw_measurement(); [x,y]=meshgrid(1:180);
truth=[90.37 89.72]; r=38;
I=uint16(2000+23000*(1+erf((hypot(x-truth(1),y-truth(2))-r)/sqrt(8))));
seed=[84 90];
[pos,~,~,d]=esf_recenter(I,seed,r,c);
assert(d.status=="converged"&&d.passes>=2&&d.passes<=3&&d.step<=c.esf_tol_px);
assert(d.rays>=54&&norm(pos(1:2)-truth)<.03&&isequal(d.first,locator_frame(I,seed,r)));
other=esf_recenter(I,[94 88],r,c);
assert(norm(other(1:2)-pos(1:2))<.001);
[bad,~,~,d]=esf_recenter(zeros(size(I),'uint16'),seed,r,c);
assert(all(isnan(bad))&&d.status=="esf_failed");
c.esf_passes=3; c.esf_tol_px=1e-15;
[bad,~,~,d]=esf_recenter(I,seed,r,c);
assert(all(isnan(bad))&&d.status=="not_converged"&&d.passes==3);
legacy=rmfield(c,{'esf_passes','esf_tol_px'});
assert(isequal(esf_recenter(I,seed,r,legacy),locator_frame(I,seed,r)));
end

function check_seed_fallback()
% The middle frame moves beyond the binary shift gate, but is still usable.
file=[tempname '.tif']; guard=onCleanup(@()delete(file));
c=cfg_raw_measurement(); c.z_mm=0; c.nframe=3;
[x,y]=meshgrid(1:160);
P=table(80,80,38,'VariableNames',{'u','v','r'});
F=table(ones(3,1),ones(3,1),zeros(3,1),(1:3)',false(3,1),false(3,1), ...
 nan(3,1),nan(3,1),nan(3,1),'VariableNames', ...
 {'fov','id','z','frame','ok','stat_keep','u','v','circle_rms_px'});
u=[84 89 86];
for k=1:3
 I=uint16(5000+22000*(1+erf((hypot(x-u(k),y-80)-38)/sqrt(8))));
 imwrite(I,file,'WriteMode','append','Compression','none');
 B=binarize_raw_frame(I,c);
 [uv,ok,~,~,err]=fit_mask_center(B,80,80,38,c,'outer');
 F.u(k)=uv(1); F.v(k)=uv(2); F.ok(k)=ok; F.circle_rms_px(k)=err;
end
info=imfinfo(file);
iter=esf_layer(file,info,1,P,c);
assert(iter.seed_source(2)=="layer_median"&&all(iter.esf_status=="converged"));
c.esf_passes=1;
a=esf_layer(file,info,1,P,c);
assert(isequal(a.seed_source,["frame";"layer_median";"frame"]));
assert(abs(a.seed_u(2)-85)<.1&&all(a.ok)&&max(abs(a.u-u'))<.1);
% Replay the historical two-stage path on identical measurements.
q.config=c; q.frames=F;
q.coverage=table(1,160,160,'VariableNames',{'fov','width_px','height_px'});
t=table(1,1,80,80,38,'VariableNames',{'fov','id','u_ref','v_ref','radius_px'});
old=locator_images(q,t,{file});
assert(isequaln([old.esf_u old.esf_v old.esf_rms],[a.u a.v a.circle_rms_px]));
c.mask_circle_rms_px=0;
b=esf_layer(file,info,1,P,c);
assert(all(b.seed_source=="reference"&b.seed_u==80&b.seed_v==80)&all(b.ok));
% V1.1 review uses the fixed reference even without stored seeds.
q.frames.ok=b.ok; q.frames.u=b.u; q.frames.v=b.v; q.frames.circle_rms_px=b.circle_rms_px;
q.zstats=table(1,1,0,true,'VariableNames',{'fov','id','z','fit_used'});
v=review_pattern_frame(q,t,1,1,file);
assert(v.ok&&v.seed_source=="fixed"&&isequal(v.seed,[80 80]));
end

function check_esf_scan()
% Two fields with three shared circles and two unique endpoints. The two
% endpoint slopes are +/-0.1 px/mm, so their half difference is 0.65 mrad.
root=tempname; mkdir(root); cleanup=onCleanup(@()rmdir(root,'s'));
c=cfg_raw_measurement(); c.z_mm=2.5:-.5:-2.5; c.nframe=4;
c.denoise_median_size=5;
% Common drift is 6.5 px at the ends of the scan.
[x,y]=meshgrid(1:512,1:420);
for signX=[1 -1]
    file=fullfile(root,sprintf('X_%g.tif',.65*signX));
    for z=c.z_mm
        u=256.5+100*signX+2.6*z;
        distance=min(hypot(x-u,y-82),hypot(x-u,y-338));
        distance=min(distance,hypot(x-u,y-210));
        distance=min(distance,hypot(x-(256.5-signX*(130+.1*z)+2.6*z),y-210));
        image=uint16(5000+22000*(1+erf((distance-250/6.5)/(sqrt(2)*(1.5+.2*z^2)))));
        for frame=1:c.nframe
            imwrite(image,file,'WriteMode','append','Compression','none');
        end
    end
end
opt=cfg_single_fov(); opt.summary_plot=false;
q=run_esf_scan(root,c,opt);
assert(strcmp(q.config.method,'esf')&&all(q.single_fov.qualified==4));
assert(~isfolder(fullfile(fileparts(fileparts(q.output)),'01_ImageOptimization')));
assert(q.config.threshold_offset_dn==0&&q.config.reference_offset_dn==0);
assert(all(q.frames.esf_status=="converged"&q.frames.last_step_px<=c.esf_tol_px));
a=q.frames(q.frames.fov==1&q.frames.id==1,:);
assert(all(a.seed_source=="frame")&&max(abs(a.seed_u-q.detected{1}.u(1)-2.6*a.z))<.2);
stats=readtable(fullfile(q.output,'Tables','SeedSummary.csv'));
assert(height(stats)==22&&sum(stats.frame)==height(q.frames)&&sum(stats.esf_failed)==0);
fc=cfg_field_fusion(); fc.cross.sensor_size_px=[512 420]; fc.plots=false; fc.draws=100;
p=run_field_fusion(q,fc,true);
assert(fusion_review_allowed(p)&&p.edges.n_fit==3);
fc.confirmed=true;
r=run_field_fusion(q,fc,true);
assert(r.summary.ready&&abs(r.summary.relative_xy_mrad-.65)<.03);
v=review_pattern_frame(q,r.overlap_observations(1,:),2,3,q.raw_files{1});
assert(v.direct&&v.ok&&v.page==7&&isfield(v,'gray')&&~isfield(v,'mask'));
row=a(a.frame==3&a.z==c.z_mm(2),:);
assert(v.seed_source=="frame"&&isequal(v.seed,[row.seed_u row.seed_v]));
% Reuse the confirmed geometry. All six runs must reproduce the known
% result without dropping any synthetic measurements.
folder=measurement_run_dir(measurement_project_root(q.output),'03_FieldFusion','Confirm');
file=fullfile(folder,'fusion.mat'); save(file,'r');
study=esf_stability(file,true);
assert(height(study.summary)==5&&all(study.summary.valid));
assert(abs(study.summary.T_mrad(3)-r.summary.relative_xy_mrad)<1e-8);
assert(all(diff(study.summary.located(1:3))>=0));
audit=esf_stability(file); S=audit.summary;
assert(isfile(audit.report)&&isequal(audit.iterative.offset_dn,[-500;0;500]));
assert(all(audit.iterative.changed_links==0)&&all(audit.iterative.changed_patterns==0));
assert(all(abs(audit.iterative.common_T-audit.iterative.T_mrad)<1e-8));
assert(height(audit.layers)==33&&sum(audit.layers.located)==3*height(q.frames));
assert(height(S)==6&&all(S.valid)&&all(S.common_points==5& S.common_links==3));
assert(all(abs(S.T_mrad-.65)<.03)&&all(abs(S.common_T-S.T_mrad)<1e-8));
assert(all(abs(S.common_U_k2-S.U_k2_mrad)<1e-8));
assert(all(audit.spread.shared_frames==height(q.frames))&&isfile(fullfile(audit.output,'spread.csv')));
c.batch2_preset=true; old=run_esf_scan(root,c,opt);
assert(old.config.esf_passes==1&&old.config.threshold_offset_dn==-500);
assert(all(old.frames.esf_status=="single")&&isequal(old.frames.u,old.frames.first_u));
% Exercise V1.2 audit replay without iteration metadata.
results=old;
results.config=rmfield(results.config,{'esf_passes','esf_tol_px'});
results.config.acquisition_toolbox_version='1.2.0';
results.frames=removevars(results.frames,{'first_u','first_v','first_rms_px', ...
 'esf_passes','last_step_px','valid_rays','esf_status'});
save(fullfile(old.output,'results.mat'),'results');
baseline=r;
r=run_field_fusion(results,fc,true);
folder=measurement_run_dir(measurement_project_root(old.output),'03_FieldFusion','Confirm');
file=fullfile(folder,'fusion.mat'); save(file,'r');
legacy=esf_stability(file);
assert(height(legacy.summary)==6&&legacy.summary.offset_dn(1)==-500);
assert(abs(legacy.summary.T_mrad(1)-r.summary.relative_xy_mrad)<1e-8);
r=baseline;
% Check that packaging an ESF solution needs no binary solution or TIFF.
for f=1:numel(q.raw_files), delete(q.raw_files{f}); end
fusion=fullfile(root,'fusion.mat'); save(fusion,'r');
s=run_locator_study(fusion,[],fullfile(q.output,'results.mat'));
assert(s.direct_esf&&height(s.Summary)==1&&~isfile(fullfile(s.output,'locator_cache.mat')));
assert(isequaln(s.Models.esf.frames,q.frames)&&all(isfinite(s.Points.focus_mm)));
d=uncertainty_diagnosis(s.Models.esf.fusion,q);
assert(d.Summary.replay_max_error_mrad<1e-8);
end
