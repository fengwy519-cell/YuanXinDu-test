function [S,Q,E,models]=solve_esf(A,q,r)
% Replay the baseline, then independently gate, refit and fuse the ESF frames.
Z=q.zstats; c=q.refine_config;
assert(~isfield(r.config,'pattern_review')&&isempty(r.config.exclude_key), ...
 '独立重筛请使用未人工取舍的 Confirm 记录');
assert(isequal(A(:,{'fov','id','z','frame'}),q.frames(:,{'fov','id','z','frame'})));
S=baseline(Z,q,r);
assert(S.valid&&abs(S.T-r.summary.relative_xy_mrad)<1e-8&& ...
 abs(S.U-r.report.summary.U_cond_k2_mrad)<1e-8,'无法复现原结果');
E=table(); mode="esf"; label="ESF";
u=A.esf_u; v=A.esf_v; valid=isfinite(u+v);
temp=tempname; mkdir(temp); guard=onCleanup(@()rmdir(temp,'s'));
F=q.frames; F.u=u; F.v=v; F.ok=valid; F.circle_rms_px=A.(mode+"_rms");
 F=F(:,{'fov','id','z','frame','u','v','ok','circle_rms_px'});
 frames=table();
 for f=1:numel(q.config.x_mm)
  g=F(F.fov==f,:); np=height(q.detected{f});
  [ip,iz,k]=ndgrid(1:np,1:numel(q.config.z_mm),1:q.config.nframe);
  z=q.config.z_mm(:);
  assert(isequal(g.id,q.detected{f}.id(ip(:)))&&isequal(g.z,z(iz(:)))&&isequal(g.frame,k(:)));
  frames=[frames;joint_frame_qc(g,np,z,q.config.nframe,c,q.config)]; %#ok<AGROW>
 end
 tmp=struct('frames',frames,'config',q.config,'coverage',q.coverage,'output',temp, ...
  'patterns',q.patterns,'single_fov_version',q.single_fov_version);
 tmp.detected=q.detected; opt=c; opt.summary_plot=false; opt.export_plots=false; opt.export_excel=false;
 tmp=refine_measurement(tmp,opt,[],temp);
 P=tmp.patterns; P.method=repmat(mode,height(P),1);
 P.original_ok=q.patterns.ok; Q=P;
 row=blank(label); row.qualified=nnz(P.ok); row.frames=sum(tmp.zstats.n(tmp.zstats.fit_used));
 row.A1=nnz(P.ok&string(P.type)=="A1"); row.A2=nnz(P.ok&string(P.type)=="A2");
 models.(mode)=struct('zstats',tmp.zstats,'frames',tmp.frames);
 if row.qualified>=2
  try
   result=run_field_fusion(tmp,r.config,true);
   models.(mode).fusion=result;
   e=result.edges; e.method=repmat(mode,height(e),1); E=e;
   row.min_pairs=min(e.n_fit); row.shape=max(e.shape_rel_xy);
   row.reason=string(result.summary.status); row.points=height(result.candidate);
   bad=find(~e.usable,1);
   if ~isempty(bad)
    row.reason=compose("F%d/F%d  配对%d  半极差%.3g  共同层变化%.3g",e.fov_a(bad),e.fov_b(bad), ...
     e.n_fit(bad),e.shape_rel_xy(bad),e.max_support_shift_mrad(bad));
   end
   if result.summary.ready
    p=result.report.points; w=result.report.worst;
    row.T=result.summary.relative_xy_mrad; row.U=result.report.summary.U_cond_k2_mrad;
    row=complete(row,p,w);
   end
  catch ex
   warning('%s',getReport(ex,'basic','hyperlinks','off')); row.reason="复算错误 "+string(ex.message);
  end
 else
  row.reason="合格观测不足";
 end
 S=[S;row];
end

function row=blank(label)
row=table(label,false,NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN,"","", ...
 'VariableNames',{'method','valid','frames','qualified','A1','A2','points','min_pairs','shape','span_x','span_y','T','U','worst','reason'});
end
function row=complete(row,p,w)
row.valid=true; row.reason="通过";
row.span_x=max(p.x)-min(p.x); row.span_y=max(p.y)-min(p.y);
row.worst=compose("F%d/%d  F%d/%d",w.fov(1),w.id(1),w.fov(2),w.id(2));
end
function row=baseline(Z,q,r)
row=blank("二值外圆"); P=r.report.points; M=r.report.sensitivity;
row.points=height(P); row.frames=sum(Z.n(Z.fit_used));
[b,a]=uncertainty_refit(r,q,Z,M.usable,false);
row.reason=b.reason;
if ~b.valid, return; end
T=r.overlap_observations; T.tx=a.angles(:,1); T.ty=a.angles(:,2); q.zstats=Z;
cfg=struct('seed',r.report.seed,'draws',numel(r.report.draws_mrad));
[~,~,draw]=field_simulation(q,T,a.L,a.corrected,a.pair,cfg);
row.min_pairs=b.min_pairs; row.shape=b.max_shape_mrad;
row.T=b.T_mrad; row.U=2*std(draw); row=complete(row,P,P(a.pair,:));
end
