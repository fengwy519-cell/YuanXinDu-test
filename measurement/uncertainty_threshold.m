function d=uncertainty_threshold(r,q,root,opt)
% Reuse the exact same archived set of circles and TIFF pages for both methods.
paths=resolve_outer_studies(q.study_paths,study_base(root));
V=available(q,paths);
if ~isfield(opt,'variants')
 labels=cellstr(compose('%s   %+.0f DN',V.method,V.dn));
 for j=1:2
  [i,ok]=listdlg('Name','阈值对照','PromptString',sprintf('选择方案 %c（实际设定值）',64+j), ...
   'ListString',labels,'SelectionMode','single','ListSize',[320 300]);
  if ~ok, d=[]; return; end
  idx(j)=i;
 end
else
 v=opt.variants; assert(isequal(size(v),[2 2]),'variants 应为两行两列的字符串数组');
 idx=zeros(1,2);
 for j=1:2
  k=find(V.method==string(v(j,1))&V.dn==str2double(string(v(j,2))));
  assert(isscalar(k),'01 缓存缺少指定候选，请用同批图像重新扫描所需增量'); idx(j)=k;
 end
end
assert(idx(1)~=idx(2),'请选择两种不同的设置');
V=V(idx,:); V.median_px=repmat(q.config.denoise_median_size,2,1);
M=r.report.sensitivity;
if ~isfield(opt,'pair_id')
 labels=compose('配对 %d   F%d / ID%d  ↔  F%d / ID%d',M.match_id,M.fov_a,M.id_a,M.fov_b,M.id_b);
 [j,ok]=listdlg('Name','偏置配对对照','PromptString','按两侧图案身份核对配对', ...
  'ListString',cellstr(["仅比较原配对方案";string(labels)]),'SelectionMode','single','ListSize',[400 300]);
 if ~ok, d=[]; return; end
 opt.pair_id=[]; if j>1, opt.pair_id=M.match_id(j-1); end
end
masks=M.usable; labels="原配对"; pair=NaN;
if ~isempty(opt.pair_id)
 pair=opt.pair_id; k=find(M.match_id==pair);
 assert(isscalar(k)&&~M.exclude_point(k),'配对不存在或该物理点已整体排除');
 labels=["参与";"退出"]; masks=[masks masks]; masks(k,:)=[true false];
 d.Target=M(k,{'match_id','fov_a','id_a','fov_b','id_b','original_support','usable'});
end
work=tempname; mkdir(work); guard=onCleanup(@()rmdir(work,'s'));
A=extract(q,paths,V(1,:),work); B=extract(q,paths,V(2,:),work);
[za,zb,d.Support]=common_support(A,B);
d.Settings=V; d.Cells=table(); d.Summary=table();
d.PointShifts=point_shifts(d.Support,q);
d.Representatives=r.report.points(:,{'obs','fov','id','x','y'});
for j=1:size(masks,2)
 x=uncertainty_refit(r,q,za,masks(:,j),false);
 y=uncertainty_refit(r,q,zb,masks(:,j),false);
 w=[x;y]; w.scheme=["A";"B"]; w.pair_state=repmat(labels(j),2,1);
 d.Cells=[d.Cells;w];
 delta=y.T_mrad-x.T_mrad; u=NaN; shift=NaN;
 if isfield(opt,'two_state_evidence') && isscalar(string(opt.two_state_evidence)) && ...
   ~ismissing(string(opt.two_state_evidence)) && strlength(strtrim(string(opt.two_state_evidence)))>0
  % Equally probable discrete states with midpoint as estimate.
  u=abs(delta)/2; shift=delta/2;
 end
 row=table(pair,labels(j),x.valid&&y.valid,x.T_mrad,y.T_mrad,delta,shift,u, ...
  'VariableNames',{'match_id','pair_state','comparable','T_A_mrad','T_B_mrad','delta_T_mrad','midpoint_minus_A_mrad','u_threshold_mrad'});
 d.Summary=[d.Summary;row];
end
if size(masks,2)==2
 effect=d.Cells.T_mrad(1:2)-d.Cells.T_mrad(3:4);
 d.PairEffect=table(["A";"B"],effect,'VariableNames',{'scheme','in_minus_out_mrad'});
end
end

function base=study_base(root)
base=fullfile(root,'01_ImageOptimization');
if ~isfolder(base), base=root; end
end

function V=available(q,paths)
V=table(); g=q.config;
for f=1:numel(paths)
 b=load(paths{f},'r'); a=b.r; h=a.config; v=a.variants;
 assert(isequaln(a.reference,q.detected{f})&&isequal(g.denoise_median_size,h.denoise_median_size), ...
  '候选与单场参考图案或滤波设置不符');
 dn=h.threshold_offset_dn+v.delta_DN; fixed=string(v.threshold_method)=="fixed";
 dn(fixed)=h.threshold_fixed_dn+v.delta_DN(fixed);
 W=table(string(v.threshold_method),dn,'VariableNames',{'method','dn'});
 if f==1, V=W; else, V=V(ismember(V,W),:); end
 if strcmp(g.threshold_method,'fixed'), base=g.threshold_fixed_dn; else, base=g.threshold_offset_dn; end
 k=find(W.method==string(g.threshold_method)&dn==base);
 assert(isscalar(k),'找不到原测量候选');
 F=q.frames(q.frames.fov==f,:); uv=reshape(a.centers(:,:,:,k,:),[],2);
 assert(isequaln(uv,[F.u F.v])&&isequal(reshape(complete_study_mask(a,k),[],1),F.ok), ...
  '原候选逐帧圆心或掩码不一致，请恢复同轮 Studies');
end
assert(height(V)>=2,'01 缓存少于两个共同候选，请补扫阈值');
end

function b=extract(q,paths,v,work)
g=q.config; g.threshold_method=char(v.method);
if v.method=="fixed", g.threshold_fixed_dn=v.dn; else, g.threshold_offset_dn=v.dn; end
a=struct(); a.recommended_cfg=g; a.study_paths=paths;
a.best_candidate=table(v.method,v.dn,'VariableNames',{'threshold_method','configured_DN'});
file=fullfile(work,'center_quality.mat'); save(file,'a');
c=q.refine_config; c.summary_plot=false; c.export_excel=false; c.export_plots=false;
b=run_single_fov(file,c);
end

function [X,Y,H]=common_support(a,b)
X=a.zstats; Y=b.zstats; A=a.frames; B=b.frames;
key={'fov','id','z'}; assert(isequal(X(:,key),Y(:,key))&&isequal(A(:,[key {'frame'}]),B(:,[key {'frame'}])));
assert(isequal(a.patterns(:,{'fov','id'}),b.patterns(:,{'fov','id'})));
[ok,idx]=ismember([X.fov X.id],[a.patterns.fov a.patterns.id],'rows'); assert(all(ok));
H=X(:,key); H.ok_A=a.patterns.ok(idx); H.ok_B=b.patterns.ok(idx);
H.n_A=X.n; H.n_B=Y.n; H.n_common=zeros(height(X),1);
H.frame_ids=strings(height(X),1);
keep=A.stat_keep&B.stat_keep;
[ok,group]=ismember([A.fov A.id A.z],[X.fov X.id X.z],'rows'); assert(all(ok));
for i=1:height(X)
 m=keep&group==i; n=nnz(m); H.n_common(i)=n;
 if n>0, H.frame_ids(i)=strjoin(string(A.frame(m))',','); end
 use=X.fit_used(i)&&Y.fit_used(i)&&H.ok_A(i)&&H.ok_B(i)&&n>=a.refine_config.min_frames;
 X.fit_used(i)=use; Y.fit_used(i)=use; X.n(i)=n; Y.n(i)=n;
 if ~use, continue; end
 x=[A.u(m) A.v(m)]; y=[B.u(m) B.v(m)];
 X{i,{'u','v','sd_u','sd_v'}}=[mean(x,1) std(x,0,1)];
 Y{i,{'u','v','sd_u','sd_v'}}=[mean(y,1) std(y,0,1)];
end
H.fit_used=X.fit_used; H.du_px=Y.u-X.u; H.dv_px=Y.v-X.v;
H.du_px(~H.fit_used)=NaN; H.dv_px(~H.fit_used)=NaN;
end

function P=point_shifts(H,q)
% Signed center changes locate the source of a T change, never an RSS term.
P=q.patterns(:,{'fov','id','x','y'});
P.n_z=zeros(height(P),1); P.du_dz_px_mm=nan(height(P),1); P.dv_dz_px_mm=P.du_dz_px_mm;
for i=1:height(P)
 k=H.fit_used&H.fov==P.fov(i)&H.id==P.id(i); P.n_z(i)=nnz(k);
 if P.n_z(i)<q.refine_config.min_z, continue; end
 z=H.z(k); z=z-mean(z); b=z'*[H.du_px(k) H.dv_px(k)]/(z'*z);
 P.du_dz_px_mm(i)=b(1); P.dv_dz_px_mm(i)=b(2);
end
end
