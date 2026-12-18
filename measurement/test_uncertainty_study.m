function test_uncertainty_study()
% End-to-end synthetic tests. No TIFF, Statistics Toolbox or user data.
root=tempname; mkdir(root); guard=onCleanup(@()rmdir(root,'s'));
paths=strings(3,1);
for j=1:3
 paths(j)=make_scan(root,j);
end
s=run_uncertainty_study('diagnose',paths(1));
assert(isfile(fullfile(s.output,'Overview.png'))&&isfile(fullfile(s.output,'study.mat')));
assert(s.Summary.replay_max_error_mrad<1e-10&&s.Summary.review_seams==1);
assert(s.Window.valid(2)&&abs(s.Summary.delta_T_Z_mrad)<1e-8);
assert(s.Summary.p975_mrad>=s.Summary.p025_mrad&&height(s.ZProfile)==22);
opt=struct('variants',["isodata" "0";"otsu" "-6000"],'pair_id',1,'plots',true);
x=run_uncertainty_study('threshold',paths(1),opt);
assert(height(x.Cells)==4&&all(x.Summary.comparable)&&all(isnan(x.Summary.u_threshold_mrad)));
assert(all(abs(x.Summary.delta_T_mrad)<1e-8)&&all(abs(x.PairEffect.in_minus_out_mrad)>.005));
assert(any(x.Support.n_common==19)&&isfile(fullfile(x.output,'Overview.png')));
opt.variants(2,:)=["isodata" "-2000"]; opt.two_state_evidence="合成等概率两状态";
opt.plots=false; y=run_uncertainty_study('threshold',paths(1),opt);
assert(all(abs(y.Summary.delta_T_mrad-.1)<1e-8)&&all(abs(y.Summary.u_threshold_mrad-.05)<1e-8));
opt.variants(2,:)=["otsu" "-10000"];
z=run_uncertainty_study('threshold',paths(1),opt);
assert(~z.Summary.comparable(1)&&isnan(z.Summary.delta_T_mrad(1))&&z.Summary.comparable(2));
a=run_uncertainty_study('repeat',paths,struct('independent',true));
assert(a.Summary.r==3&&a.Summary.nu_A==2&&isnan(a.Summary.U95_mrad)&&any(a.Direction.alert));
assert(abs(a.Summary.s_T_mrad-.01)<1e-8&&isfile(fullfile(a.output,'Overview.png')));
b=run_uncertainty_study('repeat',paths([1 1 3]),struct('independent',true,'plots',false));
assert(~b.Runs.comparable(2)&&isnan(b.Summary.u_A_mrad));
t=load(paths(1),'r'); r=t.r; u=load(fullfile(r.source_dir,'results.mat'),'results');
q=u.results; M=r.report.sensitivity;
m=edge_modes(q,r,zeros(height(r.overlap_observations),1),q.zstats);
assert(all(m.valid([1 2 4 5 6 7]))&&~m.valid(3));
assert(abs(m.T_mrad(7)-m.T_mrad(1))<1e-10&&abs(m.U_k2_mrad(7)-m.U_k2_mrad(1))<1e-10);
assert(abs(m.U_k2_mrad(1)-r.report.summary.U_cond_k2_mrad)<1e-10);
test_edge_study();
test_locator_study();
A=q.frames;
for method=["strict","half","gradient","esf"]
 A.(method+"_u")=A.u; A.(method+"_v")=A.v; A.(method+"_rms")=A.circle_rms_px;
end
k=find(A.stat_keep&A.id==4&A.fov==1,1); A.strict_u(k)=NaN;
[S,Q,~,models]=locator_compare(A,q,r,zeros(height(r.overlap_observations),1));
assert(~S.valid(S.method=="M6a 严格半高")&&S.valid(S.method=="M6b 同帧半高"));
assert(all(S.valid(S.method~="M6a 严格半高"))&&all(Q.ok==Q.original_ok));
assert(abs(S.T(S.method=="M6c 独立半高")-r.summary.relative_xy_mrad)<1e-8);
P=r.overlap_observations; P.focus_mm=zeros(height(P),1);
[~,A.obs]=ismember([A.fov A.id],[P.fov P.id],'rows');
A.wr=2+A.z.^2; A.wl=A.wr; A.wt=A.wr; A.wb=A.wr;
R=locator_focus_repeat(A,q,r,models,P);
assert(height(R)==4&&all(R.u_focus_jackknife_mrad<1e-10));
check_esf(root,S,Q,models,P,A,q);
Z=q.zstats; Z.fit_used(Z.fov==1&Z.id==4&Z.z==1)=false;
w=uncertainty_refit(r,q,Z,M.usable,true); assert(~w.valid&&isnan(w.T_mrad));
use=M.usable; use(1:2)=false; w=uncertainty_refit(r,q,q.zstats,use,false);
assert(~w.valid&&isnan(w.T_mrad));
r.report.draws_mrad(1)=r.report.draws_mrad(1)+.01;
failed=false; try, uncertainty_diagnosis(r,q); catch, failed=true; end
assert(failed);
test_budget();
disp('test_uncertainty_study PASS');
end

function path=make_scan(root,scan)
folder=fullfile(root,sprintf('scan%d',scan)); mkdir(folder);
cfg=cfg_raw_measurement(); cfg.x_mm=[4.5 -5.5]; cfg.z_mm=2.5:-.5:-2.5;
cfg.nframe=20; cfg.denoise_median_size=3; a.recommended_cfg=cfg;
a.best_candidate=table("isodata",0,'VariableNames',{'threshold_method','configured_DN'});
r.variants=table(["isodata";"otsu";"isodata";"otsu"],[0;-6000;-2000;-10000], ...
 'VariableNames',{'threshold_method','delta_DN'});
r.image_size=[800 2048]; xs={[-.8;0;.8;5],[-.8;0;.8;-8]};
for f=1:2
 r.config=cfg; r.config.x_mm=cfg.x_mm(f); r.source_file=fullfile(folder,sprintf('FOV%d.tif',f));
 u=1024.5+(cfg.x_mm(f)-xs{f}+.04*(f-1))/.0065;
 r.reference=table((1:4)',repmat("A1",4,1),u,repmat(400.5,4,1),repmat(30,4,1), ...
  'VariableNames',{'id','type','u','v','r'});
 r.centers=zeros(4,11,20,4,2); r.ok=true(4,11,20,4);
 r.thresholds=20000*ones(11,20,4); r.circle_rms=.2*ones(4,11,20,4);
 for k=1:4
  theta=.1*xs{f}+2*(f==1)+.4*(k==2);
  if f==1
   theta(1)=theta(1)+.12+1.5*(k==4);
   theta(4)=theta(4)+.02*scan+.2*(k==3);
  end
  r.centers(:,:,:,k,1)=repmat(u-tan(theta/1000)*cfg.z_mm/.0065,1,1,20);
  r.centers(:,:,:,k,2)=repmat(400.5+.002*cfg.z_mm.^2,4,1,20);
 end
 r.ok(1,3,2,2)=false;
 a.study_paths{f}=fullfile(folder,sprintf('study%d.mat',f)); save(a.study_paths{f},'r');
end
file=fullfile(folder,'center_quality.mat'); save(file,'a');
c=cfg_single_fov(); c.summary_plot=false; q=run_single_fov(file,c);
c=cfg_field_fusion(); c.plots=false; c.confirmed=true; c.draws=500;
r=run_field_fusion(q,c); assert(r.summary.ready);
path=string(fullfile(r.output,'fusion.mat'));
end

function test_budget()
v=struct('formal',true,'components',[.01 .04 .03 .02],'dof',[Inf Inf 5 Inf], ...
 'evidence',"合成算例",'seam',"corrected",'report',"mean");
s=uncertainty_budget([1.1 1.2 1.3],v,true);
assert(abs(s.u_A_mrad-.1/sqrt(3))<1e-12&&s.nu_A==2&&isnan(s.k95));
T=1.2+((-4.5:4.5)/std(-4.5:4.5))*.1;
v.report="single"; v.correction_mrad=1.2-T(1);
s=uncertainty_budget(T,v,true);
assert(s.complete_budget&&abs(s.nu_eff-15.09307717479)<1e-8);
assert(abs(s.k95-2.1303052791)<1e-8&&abs(s.U95_mrad-.24330287379)<1e-8);
v.components(3)=0; s=uncertainty_budget(T,v,true); assert(~s.complete_budget);
v.seam="clear"; s=uncertainty_budget(T,v,true); assert(~s.complete_budget);
v.components(:)=0; s=uncertainty_budget(T,v,false);
assert(abs(s.k95-2.262157163)<1e-8&&abs(s.nu_eff-9)<1e-8);
v.components(2)=NaN; s=uncertainty_budget(T,v,false); assert(~s.complete_budget);
end

function check_esf(root,S,Q,models,P,A,q)
folder=measurement_run_dir(root,'08_LocatorStudy','Run');
source=struct('test',true);
P.focus_mm(P.fov==1)=.15;
s=struct('Summary',S,'Quality',Q,'Models',models,'Points',P,'source',source);
file=fullfile(folder,'locator.mat'); save(file,'s');
save(fullfile(folder,'locator_cache.mat'),'source','A','q');
d=run_esf_report(file);
assert(abs(d.Summary.relative_xy_mrad-S.T(1))<1e-9&&d.Summary.replay_max_error_mrad<1e-9);
assert(isfile(fullfile(d.output,'04_Review.png')));
assert(all(d.Draws.fixed_mrad<=d.Draws.T_mrad+1e-9));
assert(abs(d.Summary.selection_gain_mrad+d.Summary.fixed_draw_shift_mrad-d.Summary.draw_mean_shift_mrad)<1e-9);
assert(all(d.Seams.path_fraction>=0 & d.Seams.path_fraction<=1));
assert(height(d.Seams)==1 && height(d.Joint)==3 && d.Summary.swap_count==3);
assert(max(abs(d.Joint.T_mrad-d.Summary.relative_xy_mrad-d.Pairs.omit_shift_mrad))<1e-8);
assert(all(d.Joint.T_mrad>=d.Joint.fixed_mrad-1e-9));
assert(all(d.Pairs.representative_obs~=d.Pairs.alt_obs));
assert(all(ismember(d.Pairs.representative_obs,d.Points.obs)) && ~any(ismember(d.Pairs.alt_obs,d.Points.obs)));
assert(height(d.Comparison)==2 && all(d.Comparison.valid) && all(abs(d.Comparison.delta_T)<1e-9));
assert(all(d.Reference.valid)&&abs(d.FocusOffsets.dz_mm(1)-.15)<1e-10);
assert(abs(d.FocusOffsets.offset_b_mm(1)-d.FocusOffsets.offset_a_mm(1)+.15)<1e-10);
assert(sum(d.Winners.count)==500&&height(d.Draws)==500);
assert(abs(sum(d.Points.endpoint_fraction)-2)<1e-10);
assert(isfile(fullfile(d.output,'01_Summary.png'))&&isfile(fullfile(d.output,'Tables','Seams.csv')));
assert(numel(strfind(fileread(fullfile(d.output,'Report.html')),'data:image/png;base64,'))==2);
b=models.esf; g=b; g.frames.stat_keep(:)=false;
z=esf_common_set(b.fusion,q,b,g,"empty");
assert(~z.valid&&z.points==0&&isnan(z.T_esf));
end
