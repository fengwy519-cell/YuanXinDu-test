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
assert(all(d.Z.frame_verified)&&~any(d.removed)&&isequaln(d.before,d.after));
assert(all(d.Z.frame_limit(2,:)==c.frame_floor_px));
assert(abs(d.F.ratio(27)-12)<1e-8&&d.F.state(27)=="V 超限");
assert(isequal(d.F.ratio>1,d.F.stat_flag));
assert(d.F.common_frame(103)&&d.F.in_fit(103));
assert(abs(d.F.raw_delta(103,2)-.15)<1e-8 && abs(d.F.corrected_delta(103,2))<1e-8);
assert(~d.F.has_motion(4)&&all(isnan(d.F.corrected_delta(4,:))));
assert(isequal(d.u_residual*2,[d.P.U_x_residual d.P.U_y_residual]));
assert(isequal(d.u_frame,[d.P.u_frame_x_mrad d.P.u_frame_y_mrad]));
d=pattern_quality_data(q,1,2);
assert(~d.F.has_motion(4)&&d.F.recognized(4)&&all(isfinite(d.F.corrected_delta(4,:))));
assert(~d.removed(4)&&contains(d.Z.why(4),'至少需要 16 帧'));
assert(d.Z.n(4)==15 && ~d.Z.fit_used(4) && nnz(d.F.stat_keep(61:80))==15 && ~any(d.F.in_fit(61:80)));
d=pattern_quality_data(q,1,3);
assert(d.Z.z_flag(8)&&~d.Z.fit_used(8)&&isnan(d.line(8,2))&&isfinite(d.before(8,2)));
assert(max(abs(d.line(d.Z.fit_used,2)))<1e-8);
assert(d.removed(8)&&nnz(d.removed)==1&&d.Z.z_score(8)>1);
assert(abs(d.Z.pred_error(8,2)-.4)<1e-8&&d.Z.pred_limit(8,2)==c.z_outlier_floor_px);
assert(max(abs(d.Z.z_score-max(d.Z.pred_error./d.Z.pred_limit,[],2)))<1e-9);
% The original flags win even if the archived configuration disagrees.
stale=q; stale.refine_config.frame_floor_px=1; stale.refine_config.z_outlier_floor_px=1;
bad=pattern_quality_data(stale,1,1);
assert(~bad.Z.frame_verified(2)&&bad.F.stat_flag(27)&&isnan(bad.F.ratio(27)));
bad=pattern_quality_data(stale,1,3);
assert(bad.removed(8)&&all(isnan(bad.Z.pred_limit(:)))&&contains(bad.Z.why(8),'历史记录'));
p=d.P; p.ok=false; p.max_sd_u=.2; p.rms_v=.4; p.U_x_residual=1.01;
[checks,brief]=review_pattern_gates(p,c);
assert(nnz(strcmp(checks(:,5),'超限'))==3&&contains(brief,'SD-U')&&contains(brief,'RMS-V')&&contains(brief,'U-X'));
% A radial rule would incorrectly reject frame 1. Axis equality is retained.
[keep,flag,~,lim]=refine_frame_group([.05 .05;.051 0;zeros(18,2)],true(20,1),q.refine_config);
assert(all(lim==.05)&&keep(1)&&flag(2)&&nnz(flag)==1);
broken=q; broken.frames(1,:)=[];
caught=false;
try, pattern_quality_data(broken,1,1); catch err, caught=contains(err.message,'不完整'); end
assert(caught);
fc=cfg_field_fusion(); fc.plots=false; fc.confirmed=true; fc.draws=100;
r=run_field_fusion(q,fc); assert(r.summary.ready);
A=field_selection_table(r);
for i=1:height(A)
 v=pattern_quality_data(q,A.fov(i),A.id(i));
 u=review_uncertainty_data(r,v);
 assert(u.representative==A.in_result(i)&&u.bias==A.bias_used(i));
 assert(u.n==fc.draws&&abs(2*u.check-r.report.summary.U_cond_k2_mrad)<1e-12);
 assert(abs(u.norm-r.report.summary.relative_xy_mrad)<1e-12);
 assert(max(abs(u.axes(1:2,:)-u.calculated),[],'all')<1e-10);
 if A.in_result(i)
  assert(isequal(u.axes(5,:),2*u.axes(4,:)));
 else
  assert(all(isnan(u.axes(3:5,:)),'all'));
 end
end
omit=review_omit_point(q,r,r.report.worst.obs(1));
assert(omit.dedup_count==height(r.report.points)-1&&omit.delta_T<=1e-9);
assert(abs(omit.U_cond_k2_mrad-r.report.summary.U_cond_k2_mrad-omit.delta_U)<1e-10);
fig=review_field_patterns(fullfile(r.output,'fusion.mat'),fullfile(q.output,'results.mat'),root);
closeFig=onCleanup(@()delete(fig));
findTag=@(s)findobj(fig,'Tag',s);
tabs=findTag('reviewTabs'); picker=findTag('observations');
set(picker,'Value',1); feval(get(picker,'Callback'),picker,[]);
showTab(tabs,findTag('decision'));
assert(isempty(findTag('qualityError'))&&size(get(findTag('patternGates'),'Data'),1)==7);
other=findTag('peerTable'); peerData=get(other,'Data'); assert(size(peerData,1)==2);
feval(get(other,'CellSelectionCallback'),other,struct('Indices',[2 1]));
assert(get(picker,'Value')==4);
showTab(tabs,findTag('uncertainty'));
assert(isempty(findTag('qualityError'))&&isscalar(findTag('drawHistogram')));
assert(contains(get(findTag('uncertaintyResult'),'String'),'条件 U'));
assert(strcmp(get(findTag('omitPoint'),'Enable'),enabled(A.in_result(4))));
setChoice(findTag('uncertaintyMode'),2);
assert(isempty(findTag('qualityError'))&&isscalar(findTag('uncertaintyInputs')));
assert(contains(get(findTag('fieldFormula'),'String'),'100 次'));
setChoice(picker,3);
showTab(tabs,findTag('trajectory'));
assert(numel(findTag('beforeResidual'))==2);
setChoice(findTag('trajectoryMode'),2);
assert(isscalar(findTag('zScoreLimit'))&&isscalar(findTag('zDecisionTable')));
setChoice(findTag('trajectoryMode'),1); setChoice(picker,1);
assert(isempty(findTag('beforeResidual'))&&contains(get(findTag('zDecision'),'String'),'重合'));
assert(isempty(findTag('qualityError'))&&isscalar(findTag('trajectory1'))&&isscalar(findTag('residual2')));
ax=findTag('trajectory1'); feval(get(ax,'ButtonDownFcn'),ax,[]);
assert(tabs.SelectedTab==findTag('frames')&&isscalar(findTag('frameTable')));
b=findTag('allZ'); feval(get(b,'Callback'),b,[]);
assert(isscalar(findTag('cloud11')));
ax=findTag('cloud1'); feval(get(ax,'ButtonDownFcn'),ax,[]);
assert(get(findTag('z'),'Value')==11);
tbl=findTag('frameTable'); feval(get(tbl,'CellSelectionCallback'),tbl,struct('Indices',[4 1]));
a=get(tbl,'Data'); assert(a{4,2}==204&&get(findTag('frame'),'Value')==4);
motion=findTag('motionMode');
assert(isscalar(findTag('frameBoundary'))&&isscalar(findTag('screenMean'))&&isempty(findTag('rawMean')));
assert(isscalar(findTag('frameDistance'))&&isscalar(findTag('frameScoreLimit'))&&isscalar(findTag('circleLimit')));
b=findTag('nextIssue'); feval(get(b,'Callback'),b,[]);
assert(get(findTag('z'),'Value')==10&&get(findTag('frame'),'Value')==7);
assert(contains(get(findTag('frameMessage'),'String'),'V 超限'));
setChoice(motion,1);
assert(isempty(findTag('frameBoundary'))&&isscalar(findTag('rawMean'))&&isscalar(findTag('frameScoreLimit')));
setChoice(motion,2);
assert(isempty(findTag('qualityError'))&&isscalar(findTag('frameTable')));
assert(strcmp(get(findTag('save'),'Enable'),'off')&&strcmp(get(findTag('trial'),'Enable'),'off'));
% Unapplied selections must hide stale results, even at the same observation.
sandbox=figure('Visible','off'); closeSandbox=onCleanup(@()delete(sandbox));
panels=uitabgroup(sandbox); uitab(panels);
sync=review_quality_tabs(panels,q,[],[],[]);
sync(1,3,1,1,r,false);
showTab(panels,findobj(panels,'Tag','uncertainty'));
assert(isscalar(findobj(panels,'Tag','uncertaintyTable')));
sync(1,3,1,1,r,true);
assert(isscalar(findobj(panels,'Tag','pendingTrial'))&&isempty(findobj(panels,'Tag','drawHistogram')));
sync(1,3,1,1,r,false);
assert(isempty(findobj(panels,'Tag','pendingTrial'))&&isscalar(findobj(panels,'Tag','drawHistogram')));
disp('test_pattern_quality_views passed');
end

function showTab(tabs,page)
set(tabs,'SelectedTab',page); feval(get(tabs,'SelectionChangedFcn'),tabs,[]);
end

function setChoice(ctrl,index)
set(ctrl,'Value',index); feval(get(ctrl,'Callback'),ctrl,[]);
end

function s=enabled(value)
s='off'; if value, s='on'; end
end
