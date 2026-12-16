function test_pattern_quality_views()
% End-to-end review from frozen centers, without reading a single TIFF.
root=tempname; mkdir(root); cleanup=onCleanup(@()rmdir(root,'s'));
cfg=cfg_raw_measurement(); cfg.x_mm=[4.5 -5.5]; cfg.z_mm=2.5:-.5:-2.5; cfg.nframe=20;
a.recommended_cfg=cfg;
a.best_candidate=table("isodata",0,'VariableNames',{'threshold_method','configured_DN'});
r.variants=table("isodata",0,'VariableNames',{'threshold_method','delta_DN'});
r.image_size=[800 2048]; xs={[0;1;5],[0;1;-8]};
for f=1:2
 r.config=cfg; r.config.x_mm=cfg.x_mm(f);
 u=1024.5+(cfg.x_mm(f)-xs{f}+.04*(f-1))/.0065;
 r.reference=table((1:3)',repmat("A1",3,1),u,repmat(400.5,3,1),repmat(30,3,1), ...
  'VariableNames',{'id','type','u','v','r'});
 r.centers=zeros(3,11,20,1,2); r.ok=true(3,11,20);
 r.thresholds=20000*ones(11,20); r.circle_rms=.2*ones(3,11,20);
 r.centers(:,:,:,1,1)=repmat(u-(.1*xs{f}+2*(f==1))*cfg.z_mm/6.5,1,1,20);
 r.centers(:,:,:,1,2)=400.5;
 r.ok(1,11,4)=false;                         % finite stored value but failed geometry
 r.centers(1,10,7,1,2)=401.1;                 % isolated local frame
 r.centers(:,6,3,1,2)=400.65;                 % common frame, retained
 r.centers(3,4,:,1,2)=400.9;                  % interior Z outlier
 r.ok(2,8,1:5)=false;                         % not enough remaining frames in this Z
 a.study_paths{f}=fullfile(root,sprintf('study%d.mat',f)); save(a.study_paths{f},'r');
end
file=fullfile(root,'center_quality.mat'); save(file,'a');
c=cfg_single_fov(); c.summary_plot=false;
q=run_single_fov(file,c);
d=pattern_quality_data(q,1,1);
assert(isequal(d.Z.scan_index,(11:-1:1)') && d.F.page(1)==201 && d.F.page(end)==20);
assert(all(isnan(d.F.raw_delta(4,:))) && ~d.F.recognized(4));
assert(d.F.stat_flag(27)&&~d.F.in_fit(27));
assert(d.F.common_frame(103)&&d.F.in_fit(103));
assert(abs(d.F.raw_delta(103,2)-.15)<1e-8 && abs(d.F.corrected_delta(103,2))<1e-8);
assert(~d.F.has_motion(4)&&all(isnan(d.F.corrected_delta(4,:))));
assert(isequal(d.u_residual*2,[d.P.U_x_residual d.P.U_y_residual]));
assert(isequal(d.u_frame,[d.P.u_frame_x_mrad d.P.u_frame_y_mrad]));
d=pattern_quality_data(q,1,2);
assert(d.Z.n(4)==15 && ~d.Z.fit_used(4) && nnz(d.F.stat_keep(61:80))==15 && ~any(d.F.in_fit(61:80)));
d=pattern_quality_data(q,1,3);
assert(d.Z.z_flag(8)&&~d.Z.fit_used(8)&&isnan(d.line(8,2))&&isfinite(d.before(8,2)));
assert(max(abs(d.line(d.Z.fit_used,2)))<1e-8);
broken=q; broken.frames(1,:)=[];
caught=false;
try, pattern_quality_data(broken,1,1); catch err, caught=contains(err.message,'不完整'); end
assert(caught);
fc=cfg_field_fusion(); fc.plots=false; fc.confirmed=true; fc.draws=100;
r=run_field_fusion(q,fc); assert(r.summary.ready);
fig=review_field_patterns(fullfile(r.output,'fusion.mat'),fullfile(q.output,'results.mat'),root);
closeFig=onCleanup(@()delete(fig));
findTag=@(s)findobj(fig,'Tag',s);
tabs=findTag('reviewTabs'); picker=findTag('observations');
set(picker,'Value',1); feval(get(picker,'Callback'),picker,[]);
set(tabs,'SelectedTab',findTag('trajectory')); feval(get(tabs,'SelectionChangedFcn'),tabs,[]);
assert(isempty(findTag('qualityError'))&&isscalar(findTag('trajectory1'))&&isscalar(findTag('residual2')));
ax=findTag('trajectory1'); feval(get(ax,'ButtonDownFcn'),ax,[]);
assert(tabs.SelectedTab==findTag('frames')&&isscalar(findTag('frameTable')));
b=findTag('allZ'); feval(get(b,'Callback'),b,[]);
assert(isscalar(findTag('cloud11')));
ax=findTag('cloud1'); feval(get(ax,'ButtonDownFcn'),ax,[]);
assert(get(findTag('z'),'Value')==11);
tbl=findTag('frameTable'); feval(get(tbl,'CellSelectionCallback'),tbl,struct('Indices',[4 1]));
a=get(tbl,'Data'); assert(a{4,2}==204&&get(findTag('frame'),'Value')==4);
motion=findTag('motionMode'); set(motion,'Value',2); feval(get(motion,'Callback'),motion,[]);
assert(isempty(findTag('qualityError'))&&isscalar(findTag('frameTable')));
assert(strcmp(get(findTag('save'),'Enable'),'off')&&strcmp(get(findTag('trial'),'Enable'),'off'));
disp('test_pattern_quality_views passed');
end
