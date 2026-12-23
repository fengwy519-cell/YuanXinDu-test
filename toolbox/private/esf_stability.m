function a=esf_stability(file)
% Diagnostic only. Reuse a confirmed geometry; never search for a best offset.
a=[]; [ok,info]=fileattrib(char(file)); assert(ok,'找不到 fusion.mat');
file=info.Name; b=load(file,'r'); r=b.r; c=r.acquisition;
assert(strcmp(c.method,'esf')&&isfield(c,'esf_seed_mode')&&strcmp(c.esf_seed_mode,'frame_outer'), ...
 '请选择 V1.2 或更新版本的逐帧外圆初值记录');
root=fileparts(fileparts(fileparts(file)));
[~,tag]=fileparts(strrep(r.source_dir,'\','/'));
src=fullfile(root,'02_SingleFOV',tag,'results.mat');
if ~isfile(src), src=fullfile(r.source_dir,'results.mat'); end
assert(isfile(src),'请保留与 fusion.mat 对应的单场 results.mat');
b=load(src,'results'); saved=b.results; validate_scan(saved,r);
assert(all(ismember({'seed_u','seed_v'},saved.frames.Properties.VariableNames)), ...
 '单场记录缺少逐帧初值，请选择配套的 V1.2 或更新版本的确认记录');
paths=review_image_paths(saved,root);
if all(cellfun(@isfile,paths))
 folder=fileparts(paths{1});
else
 folder=uigetdir(root,'选择本轮 X_*.tif 原图目录'); if isequal(folder,0), return; end
end
[~,x]=scan_files(folder,c); assert(isequal(x,c.x_mm),'视场列表与确认记录不一致');
tmp=tempname; mkdir(tmp); guard=onCleanup(@()rmdir(tmp,'s'));
c.output_root=tmp; c.batch2_preset=false;
defaults=cfg_raw_measurement(); c.esf_passes=defaults.esf_passes; c.esf_tol_px=defaults.esf_tol_px;
opt=r.single_config; opt.summary_plot=false; opt.export_plots=false; opt.export_excel=false;
offsets=[0 -500 500]; original=r.acquisition.threshold_offset_dn;
assert(ismember(original,offsets),'存档偏置不在对照范围');
offsets=[original setdiff(offsets,original,'stable')];
models=cell(6,1); S=table(); details=table();
for j=1:numel(offsets)
 c.threshold_offset_dn=offsets(j);
 fprintf('稳定性检查 %d/3  IsoData %+.0f DN\n',j,c.threshold_offset_dn);
 q=run_esf_scan(folder,c,opt);
 assert(isequaln(q.detected,saved.detected)&&isequal(q.coverage,saved.coverage), ...
  '零位参考图案或图像尺寸与原记录不符');
 first=first_pass(q,tmp);
 if j==1
  replay=first;
  if isfield(saved.config,'esf_passes')&&saved.config.esf_passes>1, replay=q; end
  A=saved.frames; B=replay.frames;
  assert(isequal(A(:,{'fov','id','z','frame','ok'}),B(:,{'fov','id','z','frame','ok'}))&& ...
   all(hypot(A.u(A.ok)-B.u(A.ok),A.v(A.ok)-B.v(A.ok))<1e-4)&& ...
   all(hypot(A.seed_u-B.seed_u,A.seed_v-B.seed_v)<1e-4),'原图复算与存档不符，请核对输入');
 end
 for mode=1:2
  m=first; name="single";
  if mode==2, m=q; name="iterative"; end
  h=run_field_fusion(m,r.config,true);
  pairkeys={'fov_a','id_a','fov_b','id_b'};
  assert(isequal(h.pairs(:,pairkeys),r.pairs(:,pairkeys)),'配对身份发生变化，停止对照');
  F=m.frames; P=m.patterns;
  row=table(name,offsets(j),height(F),nnz(F.ok),nnz(P.ok),sum(h.edges.n_fit), ...
   height(h.candidate),h.summary.ready,string(h.summary.status),NaN,NaN, ...
   'VariableNames',{'method','offset_dn','frames','located','qualified','links','points', ...
   'valid','status','T_mrad','U_k2_mrad'});
  row.fallback=nnz(q.frames.seed_source~="frame");
  row.nonconverged=0;
  row.first_failed=nnz(~first.frames.ok);
  row.outside_window=0; row.later_fit_failed=0;
  if mode==2
   row.nonconverged=nnz(F.esf_status=="not_converged");
   row.outside_window=nnz(F.esf_status=="outside_window");
   row.later_fit_failed=nnz(first.frames.ok&F.esf_status=="esf_failed");
  end
  if row.valid
   row.T_mrad=h.summary.relative_xy_mrad; row.U_k2_mrad=h.report.summary.U_cond_k2_mrad;
  end
  S=[S;row]; %#ok<AGROW>
  detail=P(:,{'fov','id','ok','qc_reason','nz','tx','ty','rms_u','rms_v'});
  detail.method=repmat(name,height(P),1); detail.offset_dn=repmat(offsets(j),height(P),1);
  details=[details;detail]; %#ok<AGROW>
  models{height(S)}=struct('frames',F,'zstats',m.zstats,'patterns',P,'support',h.pairs.sufficient);
 end
end
[S,common]=fixed_support(S,models,r,saved);
% For both methods compare identical jointly located frames, before QC.
joint=true(height(saved.frames),1);
for j=1:numel(models), joint=joint&models{j}.frames.ok; end
spread=table();
for name=["single" "iterative"]
 t=S(S.method==name,:);
 row=table(name,nnz(t.valid),span(t.T_mrad),span(t.U_k2_mrad),span(t.common_T),span(t.common_U_k2), ...
  'VariableNames',{'method','valid_runs','T_span_mrad','U_span_mrad','common_T_span_mrad','common_U_span_mrad'});
 row.shared_frames=nnz(joint); row.frame_p95_px=NaN; row.frame_max_px=NaN;
 if any(joint)
  ix=find(S.method==name); changes=zeros(nnz(joint),1);
  for pair=[1 2;1 3;2 3]'
   u=models{ix(pair(1))}.frames; v=models{ix(pair(2))}.frames;
   changes=max(changes,hypot(u.u(joint)-v.u(joint),u.v(joint)-v.v(joint)));
  end
  changes=sort(changes);
  row.frame_p95_px=changes(ceil(.95*numel(changes))); row.frame_max_px=changes(end);
 end
 spread=[spread;row]; %#ok<AGROW>
end
out=measurement_run_dir(root,'10_ESFStability','Run');
a=struct('output',out,'source',file,'summary',S,'spread',spread,'common',common, ...
 'patterns',details,'tolerance_px',c.esf_tol_px,'max_passes',c.esf_passes,'draws',r.config.draws,'seed',r.config.seed);
save(fullfile(out,'stability.mat'),'a');
for key={'summary','spread','common','patterns'}
 writetable(a.(key{1}),fullfile(out,[key{1} '.csv']),'Encoding','UTF-8');
end
disp(S); disp(spread);
fprintf('三个偏置的极差（单次 → 迭代，单位 mrad）\n');
fprintf('独立筛选  T %.5g → %.5g，U %.5g → %.5g\n',spread.T_span_mrad,spread.U_span_mrad);
fprintf('共同集合  T %.5g → %.5g，U %.5g → %.5g\n',spread.common_T_span_mrad,spread.common_U_span_mrad);
if any(~S.valid)||any(~isfinite(S.common_T))
 warning('部分对照未通过，NaN 表示无法比较。请查 summary.csv 中的 status 和 common_status。');
end
fprintf('仅作稳定性对照，未修改正式结果。%s\n',out);
end

function value=span(x)
value=NaN; if all(isfinite(x)), value=max(x)-min(x); end
end

function m=first_pass(q,tmp)
% Rebuild all QC decisions from the first fit, including later failures.
m=struct('config',q.config,'coverage',q.coverage,'single_fov_version',q.single_fov_version);
m.detected=q.detected; m.config.esf_passes=1; m.output=tempname(tmp); mkdir(m.output);
m.patterns=q.patterns(:,{'fov','id','type','x','y'});
for key={'tx','ty','rms_u','rms_v','u_random_sensor_x','u_random_sensor_y','nz'}
 m.patterns.(key{1})=nan(height(m.patterns),1);
end
m.patterns.ok=false(height(m.patterns),1);
% Both replay modes must retain the sampling origins for the raw-image check.
F=q.frames; base=F(:,{'fov','id','z','frame','seed_u','seed_v'});
base.u=F.first_u; base.v=F.first_v; base.circle_rms_px=F.first_rms_px;
base.ok=all(isfinite([base.u base.v base.circle_rms_px]),2);
m.frames=table(); c=m.config;
for f=1:numel(c.x_mm)
 g=base(base.fov==f,:);
 m.frames=[m.frames;joint_frame_qc(g,height(m.detected{f}),c.z_mm(:),c.nframe,q.refine_config,c)];
end
m=refine_measurement(m,q.refine_config,[],m.output);
end

function [S,D]=fixed_support(S,models,r,q)
% Intersect all six masks ONCE. Preserve confirmed representative identities.
T=r.overlap_observations; M=r.report.sensitivity; F=models{1}.frames; Z=models{1}.zstats;
keys={'fov','id','z','frame'}; keep=true(height(F),1); fit=true(height(Z),1);
good=T.ok&T.infield; use=M.usable;
for j=1:numel(models)
 m=models{j};
 assert(isequal(m.frames(:,keys),F(:,keys))&&isequal(m.zstats(:,keys(1:3)),Z(:,keys(1:3)))&& ...
  isequal(m.patterns(:,keys(1:2)),T(:,keys(1:2))),'对照记录顺序不一致');
 keep=keep&m.frames.ok&m.frames.stat_keep; fit=fit&m.zstats.fit_used;
 good=good&m.patterns.ok; use=use&m.support;
end
[ok,idx]=ismember(F{:,keys(1:3)},Z{:,keys(1:3)},'rows'); assert(all(ok));
Z.n=accumarray(idx,double(keep),[height(Z) 1]); Z.fit_used=fit&Z.n>=q.refine_config.min_frames;
[ok,obs]=ismember(Z{:,keys(1:2)},T{:,keys(1:2)},'rows'); assert(all(ok));
D=T(:,keys(1:2)); D.layers=accumarray(obs,double(Z.fit_used),[height(T) 1]);
good=good&D.layers>=q.refine_config.min_z;
P=r.report.points; P=P(good(P.obs),:); r.report.points=P;
use=use&good(M.obs_a)&good(M.obs_b);
for i=find(use)'
 za=Z.z(Z.fit_used&obs==M.obs_a(i)); zb=Z.z(Z.fit_used&obs==M.obs_b(i));
 use(i)=numel(intersect(za,zb))>=q.refine_config.min_z;
end
D.representative=ismember(T.obs,P.obs); D.support=ismember(T.obs,[M.obs_a(use);M.obs_b(use)]);
n=height(S); S.common_points=repmat(height(P),n,1); S.common_links=repmat(nnz(use),n,1);
S.common_T=nan(n,1); S.common_U_k2=nan(n,1); S.common_status=repmat("共同代表点不足",n,1);
if height(P)<2, return; end
for j=1:n
 f=models{j}.frames;
 for k=find(Z.fit_used)'
  ix=keep&idx==k; v=[f.u(ix) f.v(ix)];
  avg=mean(v,1); sd=std(v,0,1);
  Z.u(k)=avg(1); Z.v(k)=avg(2); Z.sd_u(k)=sd(1); Z.sd_v(k)=sd(2);
 end
 [row,aux]=uncertainty_refit(r,q,Z,use,false);
 S.common_status(j)=row.reason;
 if ~row.valid, continue; end
 S.common_T(j)=row.T_mrad; S.common_status(j)="ok";
 T.tx=aux.angles(:,1); T.ty=aux.angles(:,2); q.zstats=Z;
 [~,~,draw]=field_simulation(q,T,aux.L,aux.corrected,aux.pair,r.config);
 S.common_U_k2(j)=2*std(draw,0);
end
end
