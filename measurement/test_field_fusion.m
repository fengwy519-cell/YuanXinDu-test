function test_field_fusion()
check_field_alignment();
% Synthetic two FOVs, signed X mapping, known duplicate points and 0.04mm jitter.
c=cfg_cross_fov(); c.export_excel=false; c.export_plots=false;
q.config=cfg_measurement(); q.config.x_mm=[4.5 -5.5]; q.config.R=c.R; q.config.method='outer';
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
previewDir=r.output;
assert(~r.summary.ready&&isempty(r.fused)&&isnan(r.summary.relative_xy_mrad));
assert(all(isfinite(r.pair_zstats.delta_x_px))&&all(r.pairs.n_common_z==8));
assert(abs(r.edges.bias_x-2)<1e-4&&r.edges.usable);
opt.confirmed=true; opt.plots=true; r=run_field_fusion(q,opt); opt.plots=false;
assert(isfile(fullfile(r.final_output,'06_主光线倾角与图案取舍.png')));
A=plot_field_selection(fullfile(r.output,'fusion.mat'));
assert(height(A)==6&&nnz(A.in_result)==4&&nnz(A.max_pair)==2);
assert(nnz(A.status=="重合去重")==2&&nnz(A.bias_used)==4);
assert(all(A.in_result(A.max_pair))&&isequaln(A,r.selection));
assert(r.summary.ready&&height(r.fused)==4&&abs(r.summary.relative_xy_mrad-.65)<1e-4);
assert(~strcmp(previewDir,r.output)&&isfile(fullfile(previewDir,'fusion.mat')));
assert(isfile(fullfile(r.final_output,'01_测量结果汇总.xlsx')));
assert(isfile(fullfile(r.output,'Matching','cross_fov.mat')));
assert(isfile(fullfile(r.output,'Bias','bias_correction.mat')));
pairs=plot_overlap_consistency(r);
assert(all(pairs.post_xy_mrad<1e-4)&&isfile(fullfile(r.output,'Overlap_Consistency.png')));
legacy=rmfield(r,'overlap_observations');
assert(isequaln(pairs,plot_overlap_consistency(legacy)));
assert(r.report.summary.U_cond_k2_mrad<1e-8&&height(r.report.worst)==2);
assert(max(abs(sum(r.report.L,2)-1))<1e-10);
assert(isfile(fullfile(r.output,'Measurement.csv')));
% Headless smoke check of selection callbacks even without raw TIFF files.
results=q; resultfile=fullfile(q.output,'results.mat'); save(resultfile,'results');
gui=review_field_patterns(fullfile(r.output,'fusion.mat'),resultfile,q.output);
guiGuard=onCleanup(@()delete(gui));
picker=findobj(gui,'Tag','observations'); set(picker,'Value',2);
feval(get(picker,'Callback'),picker,[]);
assert(get(findobj(gui,'Tag','include'),'Value')==A.in_result(2));
assert(strcmp(get(findobj(gui,'Tag','save'),'Enable'),'off'));
clear guiGuard
% Reviewed subset: remove the -8 mm endpoint and reselect the extreme pair.
rc=opt; rc.confirmed=true; rc.plots=false;
A0=pattern_review_plan(r,q);
rc.review_baseline=r.report.summary; rc.pattern_review=A0;
same=run_field_fusion(q,rc,true);
assert(isequaln(same.report.draws_mrad,r.report.draws_mrad));
cut=A0; k=cut.fov==2&cut.id==3; cut.include(k)=false; cut.note(k)="test crop";
rc.pattern_review=cut;
trial=run_field_fusion(q,rc,true);
assert(isempty(trial.output)&&isempty(trial.final_output)&&height(trial.fused)==3);
assert(abs(trial.summary.relative_xy_mrad-.25)<1e-4&&trial.summary.excluded_points==1);
assert(~ismember(cut.obs(k),trial.report.worst.obs)&&all(trial.report.L(:,k)==0));
reviewed=run_field_fusion(q,rc);
assert(isequaln(reviewed.report.draws_mrad,trial.report.draws_mrad));
assert(isfile(fullfile(reviewed.output,'PatternReview.csv'))&&~strcmp(reviewed.output,r.output));
assert(reviewed.selection.status(k)=="人工排除");
% Explicit substitution keeps one representative and both bias observations.
swap=A0; g=swap.group==swap.group(r.pairs.obs_a(1));
swap.include(g)=~swap.include(g); swap.note(g)="switch";
rc.pattern_review=swap; trial=run_field_fusion(q,rc,true);
assert(isequal(trial.fused.obs,swap.obs(swap.include))&&trial.edges.n_fit==2);
rc.pattern_review.block_bias(r.pairs.obs_a(1))=true;
trial=run_field_fusion(q,rc,true);
assert(~trial.summary.ready&&trial.edges.n_fit==1&&isempty(trial.final_output));
rc.pattern_review.include(g)=true;
caught=false;
try, run_field_fusion(q,rc,true); catch err, caught=contains(err.message,'每个物理位置'); end
assert(caught);
% A local non-linear disturbance changes the uncertainty, not the symmetric slope.
ii=q.zstats.fov==1&q.zstats.id==3;
q.zstats.u(ii)=q.zstats.u(ii)+.01*q.zstats.z(ii).^2;
r=run_field_fusion(q,opt); a=r.report.summary;
assert(a.u_fixed_mrad>0&&abs(a.u_cond_mrad/a.u_fixed_mrad-1)<.1);
assert(abs(a.corrected_rel_xy-.65)<1e-4);
opt.bias.reference_fov=1; r=run_field_fusion(q,opt);
assert(abs(r.report.summary.u_cond_mrad-a.u_cond_mrad)<1e-9);
opt.confirmed=false;
opt.bias.min_pairs_per_edge=3; r=run_field_fusion(q,opt);
assert(~r.summary.ready&&isempty(r.fused)&&~r.edges.usable&&isempty(r.final_output));
assert(~fusion_review_allowed(r));
opt.cross.match_tol_mm=.01; opt.cross.match_min_margin_mm=.005;
r=run_field_fusion(q,opt);
assert(~r.summary.connected&&isempty(r.fused));
assert(~fusion_review_allowed(r));
end

function check_field_alignment()
f=figure('Visible','off','Units','pixels','Position',[30 30 1320 840]);
guard=onCleanup(@()close(f));
ax=gobjects(3,1);
for i=1:3
 ax(i)=subplot(3,1,i); plot([-29.8 30.1],[0 1]);
end
axis(ax(3),'equal'); xlim(ax(3),[-32 33]); xticks(ax(3),-30:10:30);
sgtitle('X alignment');
for height_mm=[8 16]
 ylim(ax(3),[0 height_mm]);
 align_field_axes(ax); drawnow;
 box=getpixelposition(ax(3)); w=min(box(3),box(4)*65/height_mm);
 for j=1:2
  assert(isequal(xlim(ax(j)),[-32 33])&&isequal(xticks(ax(j)),-30:10:30));
  p=getpixelposition(ax(j));
  assert(abs(p(3)-w)<2 && abs(p(1)+p(3)/2-box(1)-box(3)/2)<2);
 end
 assert(isequal(ylim(ax(3)),[0 height_mm])&&isequal(daspect(ax(3)),[1 1 1]));
end
end
