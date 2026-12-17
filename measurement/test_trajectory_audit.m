function test_trajectory_audit()
% Reverse Z order, one missing endpoint, same-frame motion, two threshold
% variants and one rejected reference. Never use experimental inputs.
root=tempname; mkdir(root); guard=onCleanup(@()rmdir(root,'s'));
cfg=cfg_raw_measurement(); cfg.x_mm=[4.5 -5.5]; cfg.z_mm=2.5:-.5:-2.5;
cfg.nframe=20; z=cfg.z_mm; a.recommended_cfg=cfg;
a.best_candidate=table("isodata",0,'VariableNames',{'threshold_method','configured_DN'});
r.variants=table(["isodata";"isodata";"otsu"],[0;-2000;-10000], ...
 'VariableNames',{'threshold_method','delta_DN'});
r.image_size=[800 2048]; xs={[-.8;0;.8;5],[-.8;0;.8;-8]};
for f=1:2
 r.config=cfg; r.config.x_mm=cfg.x_mm(f);
 u=1024.5+(cfg.x_mm(f)-xs{f}+.04*(f-1))/.0065;
 r.reference=table((1:4)',repmat("A1",4,1),u,repmat(400.5,4,1),repmat(30,4,1), ...
  'VariableNames',{'id','type','u','v','r'});
 r.centers=zeros(4,11,20,3,2); r.ok=true(4,11,20,3);
 r.thresholds=20000*ones(11,20,3); r.circle_rms=.2*ones(4,11,20,3);
 for j=1:3
  x=u-(.1*xs{f}+2*(f==1))*z/6.5+.02*z.^2;
  if f==1, x(4,:)=x(4,:)+.15*z.^2; end
  if j==2, x(1,:)=x(1,:)+.05*z.^2; end
  if j==3, x=x+.1*z; end
  r.centers(:,:,:,j,1)=repmat(x,1,1,20);
  r.centers(:,:,:,j,2)=repmat(400.5+.01*z.^2,4,1,20);
 end
 % A shared motion on one frame. Pattern 2 misses it, but it must cancel
 % when pattern 1 is compared to 2 on their common frames.
 r.centers(:,4,3,:,2)=r.centers(:,4,3,:,2)+.2;
 r.ok(2,4,3,:)=false;
 if f==1, r.centers(1,11,1:5,:,1)=r.centers(1,11,1:5,:,1)+.4; end
 r.ok(1,2,1:5,2)=false;
 a.study_paths{f}=fullfile(root,sprintf('study%d.mat',f)); save(a.study_paths{f},'r');
end
file=fullfile(root,'center_quality.mat'); save(file,'a');
c=cfg_single_fov(); c.summary_plot=false;
q=run_single_fov(file,c); p=fullfile(q.output,'results.mat');
d=run_trajectory_audit(p,struct('plots',false));
P=d.Points; assert(height(P)==8&&all(P.analyzed)&&~P.ok(4));
assert(P.quadratic_share(4)>.98);
assert(P.n_z(1)==10&&P.raw_n_z(1)==11&&abs(P.cx_px_mm2(1)+.02)<1e-9);
assert(abs(P.cx_px_mm2(4)+.17)<1e-9&&P.near_delta_rms_px(4)>.2);
D=d.Neighbors; k=D.fov_a==1&D.id_a==1&D.id_b==2;
assert(nnz(k)==1&&D.n_z(k)==10&&D.delta_rms_px(k)<1e-9);
assert(height(d.Overlap)==3&&all(d.Overlap.delta_rms_px<1e-9));
H=d.Thresholds; assert(height(H)==16);
k=H.fov==1&H.id==1&H.same_method;
assert(H.n_z(k)==9&&abs(H.delta_c_norm(k)-.05)<1e-9);
assert(all(abs(H.delta_theta_mrad(~H.same_method)-.65)<.001));
assert(all(H.delta_rms_px(~H.same_method)<1e-9));
fc=cfg_field_fusion(); fc.plots=false; fc.confirmed=true; fc.draws=100;
r=run_field_fusion(q,fc); assert(r.summary.ready);
d=run_trajectory_audit(fullfile(r.output,'fusion.mat'));
assert(isfile(fullfile(d.output,'Review.zip')));
figs=trajectory_photo(fullfile(d.output,'audit.mat'));
assert(numel(figs)==1&&isgraphics(figs(1))); close(figs);
assert(nnz(d.Points.worst)==2&&all(d.Overlap.match_id==r.pairs.match_id));
assert(isfile(fullfile(d.output,'Curvature.png'))&&isfile(fullfile(d.output,'Overview.png')));
plot_trajectory_point(d,1,4,d.output);
assert(isfile(fullfile(d.output,'F1_ID4.png')));
d=run_trajectory_audit(p,struct('thresholds',false,'plots',false));
assert(isempty(d.Thresholds)&&height(d.Points)==8);
% Reject a mismatched cache, but still return the unaffected field.
src=a.study_paths{1}; b=load(src,'r'); r=b.r;
r.centers(1,1,1,1,1)=0; save(src,'r');
t=run_trajectory_audit(p,struct('plots',false));
assert(all(t.Thresholds.fov==2)&&t.Cache.alternatives(1)==0&&height(t.Points)==8);
t=trajectory_fit(z(1:4)',zeros(4,2),6.5); assert(t(1)==4&&isnan(t(4)));
disp('test_trajectory_audit PASS');
end
