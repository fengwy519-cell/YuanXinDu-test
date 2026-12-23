function d=run_esf_report(file)
% V0.9.10. Refit and replay the independent ESF solution, without image I/O.
d=[];
if nargin<1 || isempty(file)
 [fn,path]=uigetfile('locator.mat','选择 08_LocatorStudy 本轮的 locator.mat');
 if isequal(fn,0), return; end
 file=fullfile(path,fn);
end
[ok,info]=fileattrib(char(file)); assert(ok,'找不到 locator.mat');
file=info.Name; a=load(file,'s');
assert(isfield(a,'s')&&isfield(a.s,'Models')&&isfield(a.s.Models,'esf'),'请选择包含 ESF 解算记录的 locator.mat');
s=a.s; m=s.Models.esf;
assert(isfield(m,'fusion')&&m.fusion.summary.ready,'ESF 独立重筛未通过融合，请核查定位目录中的 Summary.csv');
r=m.fusion; q.config=r.acquisition; q.refine_config=r.single_config; q.zstats=m.zstats;
% Refit every used observation and seam, then replay the archived draws exactly.
[d,ij,fixed]=uncertainty_diagnosis(r,q);
P=r.report.points; T=r.overlap_observations; S=d.Summary;
assert(isequal(T(:,{'fov','id'}),s.Points(:,{'fov','id'})),'焦面观测编号与融合记录不一致');
[ix,~,group]=unique(ij,'rows'); counts=accumarray(group,1);
i=ix(:,1); j=ix(:,2);
winners=table(P.fov(i),P.id(i),P.fov(j),P.id(j),counts,counts/S.draws, ...
 'VariableNames',{'fov_a','id_a','fov_b','id_b','count','fraction'});
d.Winners=sortrows(winners,'count','descend');
d.Draws=table(r.report.draws_mrad(:),P.obs(ij(:,1)),P.obs(ij(:,2)), ...
 'VariableNames',{'T_mrad','obs_a','obs_b'});
P.endpoint_fraction=accumarray(ij(:),1,[height(P) 1])/S.draws;
assert(abs(sum(P.endpoint_fraction)-2)<1e-10 && ...
 abs(mean(ismember(ij,find(P.worst)','rows'))-S.same_pair_fraction)<1e-10,'极值频率不一致');
S.method="ESF"; S.k=2; S.seed=r.report.seed; S.points=height(P);
S.span_x=S.x_max_mm-S.x_min_mm; S.span_y=S.y_max_mm-S.y_min_mm;
S.pixel_um=q.config.pixel_um; S.nframe=q.config.nframe;
S.result="单次扫描条件评定";
if S.review_seams>0, S.result="单次扫描条件评定，接缝待复核"; end
d.Summary=S; d.Points=P; d.Observations=T; d.Bias=r.bias;
d.Methods=s.Summary; d.Quality=s.Quality; d.Zstats=q.zstats;
d.Seams.max_support_shift_mrad=r.edges.max_support_shift_mrad;
d.version='0.9.10'; d.toolbox_version='1.4.0'; d.input=file; d.config=q.config; d.thresholds=q.refine_config;
d.extent_z=q.config.z_mm(:);
[d.FocusPairs,d.FocusOffsets,d.Reference]=focus_test(r,q,s.Points);
folder=fileparts(file); [base,stage]=fileparts(fileparts(folder));
if ~strcmp(stage,'08_LocatorStudy'), base=folder; end
d.Comparison=table(); d.CommonPoints=table(); d.notes=strings(0,1);
modes="original";
if isfield(s.Models,'half'), modes=["half" modes]; end
d.direct_esf=isfield(s,'direct_esf')&&s.direct_esf;
d.seed_label='外圆法存档初值';
if d.direct_esf
 modes=strings(1,0);
 d.seed_label='固定零位初值';
 if isfield(d.config,'esf_seed_mode')&&strcmp(d.config.esf_seed_mode,'frame_outer')
  mode='单次';
  if isfield(d.config,'esf_passes')&&d.config.esf_passes>1
   mode='迭代';
   d.Summary.nonconverged=nnz(m.frames.esf_status=="not_converged");
   d.Summary.rejected_after_first=nnz(isfinite(m.frames.first_u)&~m.frames.ok);
   d.Summary.frame_total=height(m.frames);
  end
  d.seed_label=sprintf('%s · 逐帧外圆初值 (IsoData %+.0f DN)',mode,d.config.threshold_offset_dn);
 end
end
d.Summary.seed_method=string(d.seed_label);
for mode=modes
 try
  if mode=="half"
   other=s.Models.half;
  else
   cache=fullfile(folder,'locator_cache.mat');
   if ~isfile(cache)
    d.notes(end+1)="缺少同目录 locator_cache.mat，跳过原法的共同点对照。"; continue
   end
   z=load(cache,'q','source','A');
   assert(isequaln(s.source,z.source)&&isequaln(z.A.esf_u,m.frames.u)&& ...
    isequaln(z.A.esf_v,m.frames.v),'定位缓存来源或圆心与本轮不一致');
   other=z.q;
  end
  [a1,a2]=esf_common_set(r,q,m,other,mode);
  d.Comparison=[d.Comparison;a1]; d.CommonPoints=[d.CommonPoints;a2];
 catch ex
  d.notes(end+1)=mode+" 对照未完成 "+string(ex.message);
  warning('%s',char(d.notes(end)));
 end
end
d=esf_sensitivity(d,r,fixed);
d.output=measurement_run_dir(base,'09_ESFReport','Run');
tables=fullfile(d.output,'Tables'); mkdir(tables);
save(fullfile(d.output,'esf_report.mat'),'d','-v7.3');
for key=fieldnames(d)'
 v=d.(key{1});
 if istable(v)&&width(v)>0, writetable(v,fullfile(tables,[key{1} '.csv']),'Encoding','UTF-8'); end
end
fprintf('ESF   T = %.5f mrad   u = %.5f mrad   U(k=2) = %.5f mrad\n%s\n', ...
 S.relative_xy_mrad,S.u_cond_mrad,S.U_cond_k2_mrad,d.output);
write_esf_report(d);
end

function [M,H,A]=focus_test(r,q,P)
% Offset(A)-offset(B) = median focus(A)-focus(B) over matched locations.
M=r.pairs(:,{'edge','fov_a','id_a','fov_b','id_b','obs_a','obs_b'});
M.dz_mm=P.focus_mm(M.obs_a)-P.focus_mm(M.obs_b);
E=r.edges; H=E(:,{'edge','fov_a','fov_b'});
n=height(r.bias); B=zeros(height(E),n); H.n=zeros(height(E),1);
H.dz_mm=nan(height(E),1); H.mad_mm=H.dz_mm;
for i=1:height(E)
 x=M.dz_mm(M.edge==E.edge(i)&isfinite(M.dz_mm)); H.n(i)=numel(x);
 if ~isempty(x), H.dz_mm(i)=median(x); H.mad_mm(i)=median(abs(x-H.dz_mm(i))); end
 B(i,[E.fov_a(i) E.fov_b(i)])=[1 -1];
end
ref=r.summary.reference_fov; cols=setdiff(1:n,ref);
offset=nan(n,1);
if all(H.n>=2)&&rank(B(:,cols))==n-1
 offset(ref)=0; offset(cols)=B(:,cols)\H.dz_mm;
end
H.offset_a_mm=offset(H.fov_a); H.offset_b_mm=offset(H.fov_b);
names=["零面";"场间焦移";"局部最锐面"];
planes=[zeros(height(P),1) offset(P.fov) P.focus_mm]; A=table();
for j=1:3
 row=uncertainty_refit(r,q,q.zstats,r.report.sensitivity.usable,false,planes(:,j));
 row.method=names(j); row.reference_fov=ref;
 if j==2 && ~all(isfinite(offset)), row.reason="场间焦面配对不足或未连通"; end
 A=[A;row];
end
A.delta_vs_zero=A.T_mrad-A.T_mrad(1);
end
