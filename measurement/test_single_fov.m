function test_single_fov()
root=tempname; mkdir(root); cleanup=onCleanup(@()rmdir(root,'s'));
cfg=cfg_raw_measurement(); cfg.x_mm=[4 -6]; cfg.z_mm=-2:.5:2; cfg.nframe=10;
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