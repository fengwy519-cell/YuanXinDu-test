function [S,Q,E,models]=locator_compare(A,q,r,focus)
% M6a/b keep representatives and bias links. M6c reruns QC and matching.
T=r.overlap_observations; Z=q.zstats; c=q.refine_config;
assert(~isfield(r.config,'pattern_review')&&isempty(r.config.exclude_key), ...
 '独立重筛请使用未人工取舍的 Confirm 记录');
assert(isequal(A(:,{'fov','id','z','frame'}),q.frames(:,{'fov','id','z','frame'})));
S=fixed("M0 原算法",Z,q,r,[]);
assert(S.valid&&abs(S.T-r.summary.relative_xy_mrad)<1e-8&& ...
 abs(S.U-r.report.summary.U_cond_k2_mrad)<1e-8,'无法复现原结果');
Q=table(); E=table(); models=struct();
if nargin>=4
 S=[S;focus_rows(q,r,focus,"原法")];
end
[ok,j]=ismember([A.fov A.id A.z],[Z.fov Z.id Z.z],'rows'); assert(all(ok));
for mode=["strict","half","gradient","esf"]
 u=A.(mode+"_u"); v=A.(mode+"_v"); valid=isfinite(u+v);
 keep=A.stat_keep&valid;
 a=Z; b=Z;
 for k=find(Z.fit_used)'
  ix=find(keep&j==k); n=numel(ix);
  a.n(k)=n; b.n(k)=n;
  if n<c.min_frames
   a.fit_used(k)=false; b.fit_used(k)=false; continue
  end
  a.u(k)=mean(A.u(ix)); a.v(k)=mean(A.v(ix));
  a.sd_u(k)=std(A.u(ix)); a.sd_v(k)=std(A.v(ix));
  b.u(k)=mean(u(ix)); b.v(k)=mean(v(ix));
  b.sd_u(k)=std(u(ix)); b.sd_v(k)=std(v(ix));
 end
 if mode=="strict"
  strict=b; strict.fit_used=Z.fit_used;
  lost=Z.fit_used&strict.n~=Z.n; strict.n(lost)=0;
  S=[S;fixed("M6a 严格半高",strict,q,r,[]); ...
   fixed("M6b 同帧原法",a,q,r,[]);fixed("M6b 同帧半高",b,q,r,[])];
  continue
 end
 if mode=="half", label="M6c 独立半高";
 elseif mode=="gradient", label="最大梯度";
 else, label="扩散函数"; end
 S=[S;fixed(label+" 同帧原法",a,q,r,[]);fixed(label+" 同帧新法",b,q,r,[])]; %#ok<AGROW>
 % No result files from experimental runs are published.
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
 P.original_ok=q.patterns.ok; Q=[Q;P]; %#ok<AGROW>
 row=blank(label); row.qualified=nnz(P.ok); row.frames=sum(tmp.zstats.n(tmp.zstats.fit_used));
 row.A1=nnz(P.ok&string(P.type)=="A1"); row.A2=nnz(P.ok&string(P.type)=="A2");
 models.(mode)=struct('zstats',tmp.zstats,'frames',tmp.frames);
 if row.qualified>=2
  try
   result=run_field_fusion(tmp,r.config,true);
   models.(mode).fusion=result;
   e=result.edges; e.method=repmat(mode,height(e),1); E=[E;e]; %#ok<AGROW>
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
 if row.valid&&nargin>=4
  S=[S;focus_rows(tmp,result,focus,label)];
 end
 clear guard %#ok<AGROW>
end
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
function row=fixed(label,Z,q,r,plane)
row=blank(label); P=r.report.points; M=r.report.sensitivity;
row.points=height(P); row.frames=sum(Z.n(Z.fit_used));
[b,a]=uncertainty_refit(r,q,Z,M.usable,false,plane);
row.reason=b.reason;
if ~b.valid, return; end
T=r.overlap_observations; T.tx=a.angles(:,1); T.ty=a.angles(:,2); q.zstats=Z;
cfg=struct('seed',r.report.seed,'draws',numel(r.report.draws_mrad));
[~,~,draw]=field_simulation(q,T,a.L,a.corrected,a.pair,cfg,plane);
row.min_pairs=b.min_pairs; row.shape=b.max_shape_mrad;
row.T=b.T_mrad; row.U=2*std(draw); row=complete(row,P,P(a.pair,:));
end

function H=focus_rows(q,r,focus,label)
Z=q.zstats; T=r.overlap_observations; W=Z; step=median(diff(sort(q.config.z_mm(:))))/5;
for i=1:height(T)
 k=find(Z.fov==T.fov(i)&Z.id==T.id(i)&Z.fit_used); z=Z.z(k);
 if isempty(z), continue; end
 if ~isfinite(focus(i)), W.fit_used(k)=false; continue; end
 [~,j]=min(abs(z-focus(i))); W.fit_used(k)=any(abs(z+z'-2*z(j))<1e-9,2);
end
H=[fixed(label+" 焦邻对称",W,q,r,[]);fixed(label+" 零面",Z,q,r,zeros(size(focus))); ...
 fixed(label+" 最锐面",Z,q,r,focus);fixed(label+" 最锐面负扰动",Z,q,r,focus-step); ...
 fixed(label+" 最锐面正扰动",Z,q,r,focus+step)];
end
