function r=run_cross_fov(source,c,stage_dir)
% Refit and match saved V0.3 results, no TIFF reads or automatic bias correction.
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1 || isempty(source)
 [f,p]=uigetfile('*.mat','Select comparison.mat or results.mat'); if isequal(f,0), r=[]; return; end
 source=fullfile(p,f);
end
if nargin<2, c=cfg_cross_fov(); end
d=cfg_cross_fov(); for k=fieldnames(d)', if ~isfield(c,k{1}), c.(k{1})=d.(k{1}); end; end
if isstruct(source), q=source; root=q.output; else, a=load(source,'results'); q=a.results; root=fileparts(char(source)); end
if isfield(q,'runs')
 ix=find(q.summary.method==string(c.method)); assert(numel(ix)==1,'Select exactly one saved method'); q=q.runs{ix};
else, c.method=q.config.method; end
if isfield(q,'refine_config'), c.min_frames=max(c.min_frames,q.refine_config.min_frames); end
assert(isfield(q,'detected')&&isfield(q,'zstats')&&isfield(q,'coverage'),'Missing saved V0.3 tables');
assert(isequal(size(c.R),[2 2])&&norm(c.R'*c.R-eye(2),'fro')<1e-8&&abs(c.R(1,2))<1e-9&&abs(c.R(2,1))<1e-9,'V0.4 assumes parallel U/V and stage axes');
assert(c.match_tol_mm>0&&c.match_tol_mm<.5&&c.match_min_margin_mm>=0,'Invalid matching gate');
X=q.config.x_mm(:); n=numel(X); p=q.config.pixel_um/1000;
assert(n>=2&&numel(unique(X))==n,'Need at least two distinct FOVs in one run');
assert(numel(q.detected)==n,'Incomplete detection tables');
C=sortrows(q.coverage,'fov'); assert(isequal(C.fov,(1:n)'),'Invalid FOV indices');
if all(ismember({'width_px','height_px'},C.Properties.VariableNames))
 W=C.width_px; H=C.height_px;
else
 A=abs(q.config.R); assert(rcond(A)>1e-8,'Cannot recover old image dimensions');
 wh=(A\[(C.xmax-C.xmin)';(C.ymax-C.ymin)'])'/p;
 assert(max(abs(wh(:)-round(wh(:))))<1e-4,'Invalid coverage dimensions'); W=round(wh(:,1)); H=round(wh(:,2));
end
assert(all(W==c.sensor_size_px(1))&&all(H>0&H<=c.sensor_size_px(2)),'Invalid full X width or Y height');
rows=c.crop_y_start_px;
if isempty(rows)&&ismember('crop_y_start_px',C.Properties.VariableNames)&&all(isfinite(C.crop_y_start_px)), rows=C.crop_y_start_px; end
if isempty(rows)&&isfield(q.config,'crop_y_start_px'), rows=q.config.crop_y_start_px; end
if isempty(rows)
 assert(c.same_y_crop_confirmed&&all(H==H(1)),'Confirm identical equal-height Y crop or supply original row');
 yorigin=(H+1)/2; y_absolute=false;
else
 if isscalar(rows), rows=repmat(rows,n,1); else, rows=rows(:); end
 assert(numel(rows)==n&&all(rows==fix(rows)&rows>=1&rows+H-1<=c.sensor_size_px(2)),'Invalid crop rows');
 yorigin=(c.sensor_size_px(2)+1)/2-rows+1; y_absolute=true;
end
G=table(); T=table(); Z=q.zstats; expected=q.config.z_mm(:);
for f=1:n
 P=q.detected{f}; off=c.R*[0;(H(f)+1)/2-yorigin(f)]*p;
 G=[G;table(f,X(f),X(f)-W(f)*p/2,X(f)+W(f)*p/2,off(2)-H(f)*p/2,off(2)+H(f)*p/2,W(f),H(f),'VariableNames',{'fov','stage_x_mm','xmin','xmax','ymin','ymax','width_px','height_px'})];
 for k=1:height(P)
  id=P.id(k); z=sortrows(Z(Z.fov==f&Z.id==id,:),'z');
  good=z.n>=c.min_frames&isfinite(z.u)&isfinite(z.v)&isfinite(z.sd_u)&isfinite(z.sd_v);
  if ismember('fit_used',z.Properties.VariableNames), good=good&z.fit_used; end
  tx=NaN; ty=NaN; ru=NaN; rv=NaN; ux=NaN; uy=NaN; ok=false; reason="too_few_z";
  nn=nnz(good); su=NaN; sv=NaN;
  if nn>0, su=max(z.sd_u(good)); sv=max(z.sd_v(good)); end
  if nn>=max(3,c.min_z)&&numel(unique(z.z(good)))==nn&&all(ismember(z.z(good),expected))
   zz=z.z(good); A=[ones(nn,1),zz]; B=A\[z.u(good),z.v(good)]; E=[z.u(good),z.v(good)]-A*B;
   theta=1000*atan(p*c.R*B(2,:)'); tx=theta(1); ty=theta(2);
   rr=sqrt(mean(E.^2,1)); ru=rr(1); rv=rr(2);
   EG=E*c.R'; uu=1000*p*sqrt(sum(EG.^2,1)/(nn-2)/sum((zz-mean(zz)).^2)); ux=uu(1); uy=uu(2);
   ok=all(rr<=c.max_resid_px)&&max(su,sv)<=c.max_frame_sd_px&&all(2*uu<=c.max_residual_U_mrad);
   reason="ok"; if ~ok, reason="rms_sd_or_residual_U"; end
  end
  xy=[X(f);0]+c.R*[P.u(k)-(W(f)+1)/2;P.v(k)-yorigin(f)]*p;
  clearance=(min([P.u(k)-.5,W(f)+.5-P.u(k),P.v(k)-.5,H(f)+.5-P.v(k)])-P.r(k))*p;
  T=[T;table(f,id,string(P.type(k)),xy(1),xy(2),P.u(k),P.v(k),P.r(k),clearance,tx,ty,ru,rv,su,sv,ux,uy,nn,ok,reason,'VariableNames',{'fov','id','type','x','y','u_ref','v_ref','radius_px','clearance_mm','tx','ty','rms_u','rms_v','max_sd_u','max_sd_v','u_x_residual','u_y_residual','nz','ok','reason'})];
 end
end
assert(~isempty(T),'No detected patterns'); T.obs=(1:height(T))';
[M,L,E]=match_cross_fov(T,G,c);
Q=table();
for i=1:height(M)
 a=T(M.obs_a(i),:); b=T(M.obs_b(i),:);
 za=Z(Z.fov==a.fov&Z.id==a.id,:); zb=Z(Z.fov==b.fov&Z.id==b.id,:);
 [zz,ia,ib]=intersect(za.z,zb.z); aa=[za.u(ia),za.v(ia)]; bb=[zb.u(ib),zb.v(ib)];
 good=za.n(ia)>=c.min_frames&zb.n(ib)>=c.min_frames&all(isfinite([aa bb]),2);
 if ismember('fit_used',Z.Properties.VariableNames), good=good&za.fit_used(ia)&zb.fit_used(ib); end
 zz=zz(good); aa=aa(good,:); bb=bb(good,:); m=numel(zz);
 M.both_ok(i)=a.ok&&b.ok; M.dtx(i)=a.tx-b.tx; M.dty(i)=a.ty-b.ty; M.n_common_z(i)=m;
 if m>=3
  A=[ones(m,1),zz]; EA=aa-A*(A\aa); EB=bb-A*(A\bb);
  diff=(aa-bb)*c.R'; B=A\diff; R=diff-A*B;
  rms=sqrt(mean(R.^2,1)); M.diff_rms_x(i)=rms(1); M.diff_rms_y(i)=rms(2);
  U=2*1000*p*sqrt(sum(R.^2,1)/(m-2)/sum((zz-mean(zz)).^2)); M.diff_Ux_residual(i)=U(1); M.diff_Uy_residual(i)=U(2);
  EA=EA*c.R'; EB=EB*c.R';
  cc=corrcoef(EA(:,1),EB(:,1)); M.resid_corr_x(i)=cc(1,2);
  cc=corrcoef(EA(:,2),EB(:,2)); M.resid_corr_y(i)=cc(1,2);
  j=find(zz==0,1); if isempty(j), origin=[NaN NaN]; else, origin=diff(j,:); end
  if isfield(c,'center_pair_displacements')&&c.center_pair_displacements
   origin=mean(diff,1);
  end
  dif=diff-origin;
  Q=[Q;table(repmat(i,m,1),zz,dif(:,1),dif(:,2),R(:,1),R(:,2),'VariableNames',{'match_id','z','delta_x_px','delta_y_px','residual_x_px','residual_y_px'})];
 end
end
for i=1:height(E)
 a=M(M.edge==E.edge(i)&M.both_ok,:); E.valid_pairs(i)=height(a);
 if ~isempty(a)
  E.mean_dtx(i)=mean(a.dtx); E.mean_dty(i)=mean(a.dty);
  if height(a)>1, E.sd_dtx(i)=std(a.dtx); E.sd_dty(i)=std(a.dty); end
  E.max_delta(i)=max(hypot(a.dtx,a.dty));
 end
end
% Group candidates; retain all original observations. Reject ambiguous group with same FOV twice.
parent=1:height(T);
for i=1:height(M)
 a=parent(M.obs_a(i)); b=parent(M.obs_b(i)); if a~=b, parent(parent==b)=a; end
end
T.group=parent'; T.selected=false(height(T),1); T.group_conflict=false(height(T),1);
infield=true(height(T),1);
if ~isempty(c.field_bounds_mm)
 b=c.field_bounds_mm; infield=T.x>=b(1)&T.x<=b(2)&T.y>=b(3)&T.y<=b(4);
end
T.infield=infield;
for g=unique(parent(:))'
 members=find(parent'==g); ix=members(T.ok(members)&infield(members)); if isempty(ix), continue; end
 if numel(unique(T.fov(members)))<numel(members), T.group_conflict(members)=true; T.selected(ix)=true; continue; end
 [~,j]=sortrows([-T.clearance_mm(ix),hypot(T.rms_u(ix),T.rms_v(ix))],[1 2]); T.selected(ix(j(1)))=true;
end
V=T(T.ok&infield,:); D=T(T.selected,:);
s0=calc_relative_theta(V); s1=calc_relative_theta(D);
coverage_connected=all(E.overlap_x_mm>0); match_connected=all(E.valid_pairs>=c.min_matches_per_edge);
reviewed=c.accept_matches&&match_connected&&~any(T.group_conflict);
S=table(string(c.method),height(V),height(D),height(M),coverage_connected,match_connected,reviewed,y_absolute,s0.x,s0.y,s0.xy,s1.x,s1.y,s1.xy,'VariableNames',{'method','raw_valid','unique_valid','matched_pairs','x_coverage_connected','match_chain_connected','matches_reviewed','absolute_y','raw_relative_x','raw_relative_y','raw_relative_xy','dedup_relative_x','dedup_relative_y','dedup_relative_xy'});
if ~isfolder(root), mkdir(root); end
if nargin>=3&&~isempty(stage_dir)
 out=stage_dir; assert(~isfolder(out)&&~isfile(out),'Output already exists');
 [ok,msg]=mkdir(out); assert(ok,'%s',msg);
else
stem=fullfile(root,['CrossFOV_' char(c.method) '_' datestr(now,'yyyymmdd_HHMMSS')]); out=stem; j=1;
while isfolder(out), out=sprintf('%s_%02d',stem,j); j=j+1; end; mkdir(out);
end
r=struct('output',out,'config',c,'summary',S,'observations',T,'matches',M,'overlap_candidates',L,'edges',E,'coverage',G,'pair_zstats',Q,'raw_valid',V,'dedup',D,'relative_raw',s0,'relative_dedup',s1);
save(fullfile(out,'cross_fov.mat'),'r');
writetable(S,fullfile(out,'summary.csv')); writetable(T,fullfile(out,'observations.csv')); writetable(M,fullfile(out,'matches.csv')); writetable(E,fullfile(out,'edges.csv')); writetable(L,fullfile(out,'overlap_candidates.csv')); writetable(D,fullfile(out,'deduplicated.csv')); writetable(G,fullfile(out,'coverage.csv'));
if ~isempty(Q), writetable(Q,fullfile(out,'pair_zstats.csv')); end
if c.export_excel
 file=fullfile(out,'cross_fov.xlsx'); writetable(S,file,'Sheet','Summary'); writetable(T,file,'Sheet','Observations'); writetable(M,file,'Sheet','Matches'); writetable(E,file,'Sheet','Edges'); writetable(L,file,'Sheet','Candidates'); writetable(D,file,'Sheet','Deduplicated'); writetable(G,file,'Sheet','Coverage');
 if ~isempty(Q), writetable(Q,file,'Sheet','PairZStats'); end
 if ~isempty(s1.pair), writetable(D(s1.pair,:),file,'Sheet','WorstPair'); writetable(D(s1.pair_x,:),file,'Sheet','WorstPairX'); writetable(D(s1.pair_y,:),file,'Sheet','WorstPairY'); end
end
if c.export_plots, plot_cross_fov(out,T,G,M,D); end
disp(S); disp(E); fprintf('Cross-FOV output: %s\n',out);
if ~reviewed, warning('Dedup is provisional: review match map and valid match chain before use.'); end
end
