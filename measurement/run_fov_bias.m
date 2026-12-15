function r=run_fov_bias(source,c,stage_dir)
% V0.5 postprocessing: use existing cross_fov.mat, no TIFF or centroid refit.
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1 || isempty(source)
 [f,p]=uigetfile('*.mat','Select cross_fov.mat'); if isequal(f,0), r=[]; return; end
 source=fullfile(p,f);
end
if nargin<2, c=cfg_fov_bias(); end
d=cfg_fov_bias(); for k=fieldnames(d)', if ~isfield(c,k{1}), c.(k{1})=d.(k{1}); end; end
if isstruct(source), q=source; root=q.output; else, a=load(source,'r'); q=a.r; root=fileparts(char(source)); end
assert(all(isfield(q,{'observations','matches','edges','coverage','dedup'})),'Expected V0.4 cross_fov result');
T=q.observations; M=q.matches; G=sortrows(q.coverage,'fov'); E=q.edges;
ids=G.fov; n=height(G); ne=height(E); assert(n>=2,'Need multiple FOVs');
assert(c.min_pairs_per_edge>=2 && c.max_shape_rel_mrad>=0,'Invalid diagnostic thresholds');
assert(numel(unique(ids))==n && numel(unique(T.obs))==height(T),'Duplicate observation indices');
ref=c.reference_fov; if ~ismember(ref,ids), ref=ids(ceil(n/2)); end
[~,ri]=ismember(ref,ids); cols=setdiff(1:n,ri);
% No unmatched, ambiguous or failed observation enters the bias fit.
[fa,ia]=ismember(M.obs_a,T.obs); [fb,ib]=ismember(M.obs_b,T.obs);
assert(all(fa&fb),'Unresolved observation IDs');
A=T(ia,:); B=T(ib,:);
assert(all(A.fov==M.fov_a & B.fov==M.fov_b & A.type==B.type),'Invalid match endpoints');
M.usable=M.both_ok & A.ok & B.ok & all(isfinite([A.tx A.ty B.tx B.ty]),2);
M.dtx=A.tx-B.tx; M.dty=A.ty-B.ty;
M.fit_dx=nan(height(M),1); M.fit_dy=M.fit_dx; M.post_dx=M.fit_dx; M.post_dy=M.fit_dx;
M.loo_dx=M.fit_dx; M.loo_dy=M.fit_dx;
% Compare relative distribution on identical physical points, not all nominal
% overlap detections. One point cannot measure a relative range.
names={'n_fit','bias_x','bias_y','rel_A_x','rel_A_y','rel_A_xy','rel_B_x','rel_B_y','rel_B_xy','shape_rel_x','shape_rel_y','shape_rel_xy','centered_rms_xy','max_centered_xy','max_loo_xy','edge_Ux_scatter','edge_Uy_scatter'};
for k=names, E.(k{1})=nan(ne,1); end
E.status=repmat("no_pairs",ne,1);
C=nan(2,2,ne); L=zeros(ne,n); Y=nan(ne,2);
for j=1:ne
 [ok1,aa]=ismember(E.fov_a(j),ids); [ok2,bb]=ismember(E.fov_b(j),ids);
 assert(ok1&&ok2&&aa~=bb,'Invalid edge');
 L(j,aa)=1; L(j,bb)=-1;
 ix=find(M.edge==E.edge(j)&M.usable); m=numel(ix); E.n_fit(j)=m;
 if m==0, continue; end
 assert(all(A.fov(ix)==E.fov_a(j)&B.fov(ix)==E.fov_b(j)),'Edge orientation mismatch');
 D=[M.dtx(ix) M.dty(ix)]; mu=mean(D,1); Y(j,:)=mu; E.bias_x(j)=mu(1); E.bias_y(j)=mu(2);
 if m==1, E.status(j)="single_pair_unverified"; continue; end
 sa=calc_relative_theta(A(ix,:)); sb=calc_relative_theta(B(ix,:));
 E.rel_A_x(j)=sa.x; E.rel_A_y(j)=sa.y; E.rel_A_xy(j)=sa.xy;
 E.rel_B_x(j)=sb.x; E.rel_B_y(j)=sb.y; E.rel_B_xy(j)=sb.xy;
 dd=table(D(:,1),D(:,2),'VariableNames',{'tx','ty'}); ss=calc_relative_theta(dd);
 E.shape_rel_x(j)=ss.x; E.shape_rel_y(j)=ss.y; E.shape_rel_xy(j)=ss.xy;
 res=D-mu; E.centered_rms_xy(j)=sqrt(mean(sum(res.^2,2))); E.max_centered_xy(j)=max(hypot(res(:,1),res(:,2)));
 loo=res*m/(m-1); M.loo_dx(ix)=loo(:,1); M.loo_dy(ix)=loo(:,2); E.max_loo_xy(j)=max(hypot(loo(:,1),loo(:,2)));
 C(:,:,j)=cov(D,0)/m; E.edge_Ux_scatter(j)=2*sqrt(max(0,C(1,1,j))); E.edge_Uy_scatter(j)=2*sqrt(max(0,C(2,2,j)));
 E.status(j)="shape_consistent_candidate";
 if m<c.min_pairs_per_edge, E.status(j)="few_pairs";
 elseif ss.xy>c.max_shape_rel_mrad, E.status(j)="shape_mismatch"; end
end
% Equal weights per matched observation, equivalent to edge mean weighted by count.
use=E.n_fit>0; L0=L(use,cols); w=sqrt(E.n_fit(use)); connected=rank(L0)==n-1;
bias=nan(n,2); H=nan(n,ne);
if connected
 J=(L0.*w)\diag(w); bias=zeros(n,2); bias(cols,:)=J*Y(use,:);
 H=zeros(n,ne); H(cols,use)=J;
 for i=1:height(M)
  [~,a]=ismember(A.fov(i),ids); [~,b]=ismember(B.fov(i),ids);
  v=bias(a,:)-bias(b,:); M.fit_dx(i)=v(1); M.fit_dy(i)=v(2);
  M.post_dx(i)=M.dtx(i)-v(1); M.post_dy(i)=M.dty(i)-v(2);
 end
end
% Conditional covariance: independent edge means, empirical between-pattern
% scatter only. A singleton has unknown scatter, never zero. Shared FOVs may
% correlate edge errors; not a full uncertainty or a confidence interval.
Ux=nan(n,1); Uy=Ux;
if connected
 for i=1:n
  S=path_cov(H(i,:),C); Ux(i)=2*safe_sqrt(S(1,1)); Uy(i)=2*safe_sqrt(S(2,2));
 end
end
F=table(ids,G.stage_x_mm,bias(:,1),bias(:,2),Ux,Uy,'VariableNames',{'fov','stage_x_mm','bias_x','bias_y','U_bias_x_scatter','U_bias_y_scatter'});
% Retain exactly the same dedup point set before/after correction.
P=q.dedup; raw=calc_relative_theta(P);
P.tx_raw=P.tx; P.ty_raw=P.ty;
P.tx_corrected=nan(height(P),1); P.ty_corrected=P.tx_corrected;
T.tx_corrected=nan(height(T),1); T.ty_corrected=T.tx_corrected;
corr=struct('x',NaN,'y',NaN,'xy',NaN,'pair',[],'pair_x',[],'pair_y',[]);
W=table('Size',[0 9],'VariableTypes',{'string','double','double','double','double','double','double','double','double'},'VariableNames',{'direction','obs_a','obs_b','fov_a','fov_b','relative_mrad','U_bias_x_scatter','U_bias_y_scatter','U_bias_projected_scatter'});
if connected
 [ok,ix]=ismember(P.fov,ids); assert(all(ok),'Unknown dedup FOV');
 P.tx_corrected=P.tx_raw-bias(ix,1); P.ty_corrected=P.ty_raw-bias(ix,2);
 [ok,ix]=ismember(T.fov,ids); assert(all(ok),'Unknown observation FOV');
 T.tx_corrected=T.tx-bias(ix,1); T.ty_corrected=T.ty-bias(ix,2);
 V=P; V.tx=V.tx_corrected; V.ty=V.ty_corrected; corr=calc_relative_theta(V);
 pairs={corr.pair_x,corr.pair_y,corr.pair}; dirs=["X","Y","XY"]; vals=[corr.x corr.y corr.xy];
 for j=1:3
  pair=pairs{j}; if isempty(pair), continue; end
  a=P(pair(1),:); b=P(pair(2),:); [~,ia0]=ismember(a.fov,ids); [~,ib0]=ismember(b.fov,ids);
  S=path_cov(H(ia0,:)-H(ib0,:),C)/4; % half difference covariance
  v=[a.tx_corrected-b.tx_corrected;a.ty_corrected-b.ty_corrected];
  if j==1, u=[1;0]; elseif j==2, u=[0;1]; elseif norm(v)>0, u=v/norm(v); else, u=[NaN;NaN]; end
  W(end+1,:)={dirs(j),a.obs,b.obs,a.fov,b.fov,vals(j),2*safe_sqrt(S(1,1)),2*safe_sqrt(S(2,2)),2*safe_sqrt(u'*S*u)};
 end
end
shape_ok=all(E.status=="shape_consistent_candidate"); low=~shape_ok||~connected||~c.matches_confirmed;
if ismember('group_conflict',T.Properties.VariableNames), low=low||any(T.group_conflict); end
S=table(ref,connected,c.matches_confirmed,shape_ok,low,height(P),raw.x,raw.y,raw.xy,corr.x,corr.y,corr.xy, ...
 'VariableNames',{'reference_fov','connected','matches_confirmed','all_edges_shape_consistent','low_confidence','dedup_count','raw_rel_x','raw_rel_y','raw_rel_xy','corrected_rel_x','corrected_rel_y','corrected_rel_xy'});
if nargin>=3&&~isempty(stage_dir)
 out=stage_dir; assert(~isfolder(out)&&~isfile(out),'Output already exists');
 [ok,msg]=mkdir(out); assert(ok,'%s',msg);
else
stem=fullfile(root,['BiasCorrection_' datestr(now,'yyyymmdd_HHMMSS')]); out=stem; k=1;
while isfolder(out), out=sprintf('%s_%02d',stem,k); k=k+1; end; mkdir(out);
end
r=struct('output',out,'config',c,'summary',S,'edges',E,'bias',F,'matches',M,'observations',T,'dedup',P,'worst_pairs',W,'relative_raw',raw,'relative_corrected',corr,'edge_covariance',C,'bias_edge_map',H);
save(fullfile(out,'bias_correction.mat'),'r');
tables={S,E,F,M,T,P,W}; names={'Summary','Overlap','FOV_Bias','Matches','Observations','Deduplicated','WorstPairs'};
for j=1:numel(names), writetable(tables{j},fullfile(out,[names{j} '.csv'])); end
if c.export_excel
 x=fullfile(out,'bias_correction.xlsx'); for j=1:numel(names), writetable(tables{j},x,'Sheet',names{j}); end
end
if c.export_plots, plot_fov_bias(out,r,A,B); end
disp(S); disp(E(:,{'edge','n_fit','bias_x','bias_y','rel_A_xy','rel_B_xy','shape_rel_xy','status'})); disp(F);
fprintf('Candidate correction only; no full uncertainty or acceptance. Output: %s\n',out);
if low, warning('Correction has unverified or weak overlap constraints; do not use for formal acceptance.'); end
end
function S=path_cov(h,C)
S=zeros(2);
for j=find(abs(h)>1e-10)
 if any(~isfinite(C(:,:,j)),'all'), S=nan(2); return; end
 S=S+h(j)^2*C(:,:,j);
end
end

function v=safe_sqrt(x)
if ~isfinite(x), v=NaN; else, v=sqrt(max(0,x)); end
end
