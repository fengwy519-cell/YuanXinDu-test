function d=uncertainty_repeats(R,Q,opt)
% Compare scans by physical coordinates, not by local pair or detection IDs.
n=numel(R); assert(n>=2,'重扫至少选择两轮');
assert(isfield(opt,'independent')&&isequal(opt.independent,true), ...
 '请核实各轮均独立重新走台并采集，且记录了失败轮次');
if ~isfield(opt,'budget'), opt.budget=struct(); end
base=find(~cellfun(@isempty,Q),1); S=table(); H=table(); E=table();
for i=1:n
 r=R{i}; q=Q{i}; ok=~isempty(q);
 row=table(i,ok,string(r.summary.status),NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN, ...
  'VariableNames',{'run','comparable','reason','T_mrad','u_cond_mrad','n_points','x_min_mm','x_max_mm', ...
  'fov_a','id_a','fov_b','id_b','review_seams'});
 if ~ok, S=[S;row]; continue; end
 a=uncertainty_diagnosis(r,q); t=a.Summary;
 row{1,4:end}=[t.relative_xy_mrad t.u_cond_mrad t.dedup_count t.x_min_mm t.x_max_mm ...
  t.fov_a t.id_a t.fov_b t.id_b t.review_seams];
 reason=compare_protocol(R{base},Q{base},r,q);
 for j=1:i-1
  if isempty(Q{j}), continue; end
  f=Q{j}.frames;
  if isequaln([f.u f.v],[q.frames.u q.frames.v]) || same_source(Q{j},q)
   reason=string(sprintf('原图路径或圆心记录与第 %d 轮重复',j)); break
  end
 end
 row.comparable=strlength(reason)==0;
 if ~row.comparable, row.reason=reason; end
 S=[S;row];
 p=a.Pairs; p.run=repmat(i,height(p),1); p.reference_pair=nan(height(p),1);
 A=r.overlap_observations; B=R{base}.overlap_observations;
 m=R{base}.report.sensitivity; m=m(m.usable,:);
 for h=1:height(p)
  left=counterpart(A(p.obs_a(h),:),B,r.config.cross.match_tol_mm,true);
  right=counterpart(A(p.obs_b(h),:),B,r.config.cross.match_tol_mm,true);
  k=find(m.obs_a==left&m.obs_b==right);
  if isscalar(k), p.reference_pair(h)=m.match_id(k); end
 end
 H=[H;p]; e=a.Seams; e.run=repmat(i,height(e),1); E=[E;e];
end
d.Runs=S; d.PairHistory=H; d.SeamHistory=E;
if ~all(S.comparable)
 d.Summary=table(n,false,"有失败、重复或不可比轮次，未合并",NaN,NaN,NaN, ...
  'VariableNames',{'r','complete_budget','status','u_A_mrad','k95','U95_mrad'}); return
end
% Follow the same physical pair in the same orientation over repeated scans.
D=table(); inconsistent=false;
for k=unique(H.reference_pair(isfinite(H.reference_pair)))'
 t=H(H.reference_pair==k,:); x=[t.res_x_mrad t.res_y_mrad]; avg=mean(x,1);
 e=E(E.edge==t.edge(1),:);
 common=height(t)==n && numel(unique(t.run))==n;
 cosine=(x*avg')./(hypot(x(:,1),x(:,2))*norm(avg));
 aligned=common && all(cosine>=cosd(30)) && norm(avg)>1e-10;
 excess=nnz(e.review); alert=aligned&&excess>=2;
 D=[D;table(k,t.edge(1),height(t),avg(1),avg(2),common,aligned,excess,alert, ...
  'VariableNames',{'reference_pair','edge','runs','mean_x_mrad','mean_y_mrad','common','aligned','excess_runs','alert'})];
 inconsistent=inconsistent||~common;
end
inconsistent=inconsistent||any(~isfinite(H.reference_pair));
d.Direction=D;
if inconsistent && isfield(opt.budget,'formal') && opt.budget.formal
 opt.budget.formal=false;
end
[d.Summary,d.Components]=uncertainty_budget(S.T_mrad,opt.budget,any(D.alert));
d.Summary.rms_u_cond_mrad=sqrt(mean(S.u_cond_mrad.^2));
d.Summary.pair_support_changed=inconsistent;
if inconsistent
 d.Summary.status=d.Summary.status+"，接缝配对集变化须单独核对";
end
end

function out=same_source(a,b)
out=false;
if ~isfield(a,'raw_files')||~isfield(b,'raw_files'), return; end
x=a.raw_files(:); y=b.raw_files(:);
if iscell(x), x=x(~cellfun(@isempty,x)); end
if iscell(y), y=y(~cellfun(@isempty,y)); end
x=replace(string(x),"\","/"); y=replace(string(y),"\","/");
x=x(~ismissing(x)&strlength(x)>0); y=y(~ismissing(y)&strlength(y)>0);
out=any(ismember(x,y));
end

function reason=compare_protocol(a,p,b,q)
reason="";
for name={'x_mm','z_mm','nframe','pixel_um','R','field_bounds_mm','method','threshold_method', ...
 'threshold_hist_bins','denoise_median_size','mask_polarity','crop_y_start_px','outer_max_rms_px'}
 k=name{1};
 if ~same_field(p.config,q.config,k), reason="采集或算法设置不同 "+string(k); return; end
end
if strcmp(p.config.threshold_method,'fixed'), key='threshold_fixed_dn'; else, key='threshold_offset_dn'; end
if ~same_field(p.config,q.config,key)||~isequaln(p.coverage,q.coverage)
 reason="阈值或采样区域不同"; return
end
for name={'min_frames','min_z','min_patterns','common_fraction','frame_mad_k','frame_floor_px', ...
 'max_frame_reject_fraction','z_outlier_enable','z_outlier_k','z_outlier_floor_px', ...
 'z_outlier_dominance','max_frame_sd_px','max_resid_px','max_residual_U_mrad'}
 if ~same_field(p.refine_config,q.refine_config,name{1}), reason="单场判据不同 "+string(name{1}); return; end
end
for name={'match_tol_mm','match_min_margin_mm','min_matches_per_edge','crop_y_start_px','sensor_size_px'}
 if ~same_field(a.config.cross,b.config.cross,name{1}), reason="匹配设置不同 "+string(name{1}); return; end
end
if a.config.max_support_shift_mrad~=b.config.max_support_shift_mrad|| ...
 a.config.bias.min_pairs_per_edge~=b.config.bias.min_pairs_per_edge|| ...
 a.config.bias.max_shape_rel_mrad~=b.config.bias.max_shape_rel_mrad
 reason="融合判据不同"; return
end
A=a.report.points; B=b.report.points;
if height(A)~=height(B), reason="物理点数量不同"; return; end
ix=nan(height(A),1);
for j=1:height(A)
 ix(j)=counterpart(A(j,:),B,a.config.cross.match_tol_mm,false);
end
if any(isnan(ix))||numel(unique(ix))~=height(A), reason="实际覆盖变化或图案身份不唯一"; end
end

function yes=same_field(a,b,k)
yes=~isfield(a,k)&&~isfield(b,k) || (isfield(a,k)&&isfield(b,k)&&isequaln(a.(k),b.(k)));
end

function idx=counterpart(t,P,tol,byfield)
k=P.type==t.type & hypot(P.x-t.x,P.y-t.y)<=tol;
if byfield, k=k&P.fov==t.fov; end
idx=NaN; if nnz(k)==1, idx=find(k); end
end
