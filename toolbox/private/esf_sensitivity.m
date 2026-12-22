function d=esf_sensitivity(d,r,fixed)
% Keep the reported observations and point estimate immutable.
% Compare one perturbation stream, then vary the bias support and the
% representative separately. None of these contrasts is an extra variance.
P=d.Points; T=d.Observations; E=d.Seams; M=d.Pairs; S=d.Summary;
C=[P.tx P.ty]; t=S.relative_xy_mrad; I=find(P.worst);
assert(numel(I)==2 && isequal(T.obs,(1:height(T))'));
D=d.Draws; D.fixed_mrad=fixed(:);
D.selection_gain_mrad=D.T_mrad-D.fixed_mrad;
assert(all(D.selection_gain_mrad>=-1e-9),'固定点对超过全场最大值');
S.fixed_draw_shift_mrad=mean(fixed)-t;
S.fixed_draw_sd_mrad=std(fixed);
S.selection_gain_mrad=mean(D.selection_gain_mrad);
S.sim_mean_mrad=mean(D.T_mrad); S.sim_median_mrad=median(D.T_mrad);
S.sim_inside_2u=mean(abs(D.T_mrad-t)<=S.U_cond_k2_mrad);
assert(abs(S.draw_mean_shift_mrad-S.fixed_draw_shift_mrad-S.selection_gain_mrad)<1e-8);
% B*bias=mean differences. H maps edge means to field offsets.
n=height(r.bias); ne=height(E); B=zeros(ne,n);
for j=1:ne, B(j,[E.fov_a(j) E.fov_b(j)])=[1 -1]; end
cols=setdiff(1:n,r.summary.reference_fov);
assert(ne==n-1 && rank(B(:,cols))==ne,'需要连通的相邻视场链');
H=zeros(n,ne); H(cols,:)=B(:,cols)\eye(ne);
G=H(P.fov,:);
M.x_mm=(T.x(M.obs_a)+T.x(M.obs_b))/2;
M.y_mm=(T.y(M.obs_a)+T.y(M.obs_b))/2;
M.type=T.type(M.obs_a);
M.res_norm_mrad=hypot(M.res_x_mrad,M.res_y_mrad);
[ok,k]=ismember(M.edge,E.edge); assert(all(ok));
% Omitting pair i shifts that edge mean by -res_i/(m-1).
M.bias_dx_mrad=-M.res_x_mrad./(E.n_fit(k)-1);
M.bias_dy_mrad=-M.res_y_mrad./(E.n_fit(k)-1);
M.fixed_shift_mrad=nan(height(M),1);
M.swap_shift_mrad=nan(height(M),1); M.alt_obs=M.swap_shift_mrad;
M.representative_obs=M.swap_shift_mrad;
minPairs=max([2 r.config.cross.min_matches_per_edge r.config.bias.min_pairs_per_edge]);
M.enough_after_omit=M.omit_n>=minPairs;
assert(all(M.omit_n==E.n_fit(k)-1));
for i=1:height(M)
 c=C-G(:,k(i))*[M.bias_dx_mrad(i) M.bias_dy_mrad(i)];
 M.fixed_shift_mrad(i)=norm(diff(c(I,:),1,1))/2-t;
 % Cross-check our transfer matrix against the archived one-at-a-time refits.
 assert(abs(diameter(c)-t-M.omit_shift_mrad(i))<1e-8,'逐对退出复算不符');
 % Keep both original bias and the physical sample. Switch only the source.
 ids=[M.obs_a(i) M.obs_b(i)]; [used,pos]=ismember(ids,P.obs);
 if nnz(used)~=1, continue; end
 alt=ids(~used); row=pos(used);
 if ~T.infield(alt)||~T.ok(alt)||T.group(alt)~=P.group(row), continue; end
 c=C; c(row,:)=[T.tx_corrected(alt) T.ty_corrected(alt)];
 M.representative_obs(i)=P.obs(row); M.alt_obs(i)=alt;
 M.swap_shift_mrad(i)=diameter(c)-t;
end
E.path_fixed=abs(G(I(1),:)-G(I(2),:))'>.5;
E.path_fraction=mean(abs(H(T.fov(D.obs_a),:)-H(T.fov(D.obs_b),:))>.5,1)';
E.rms_over_p95=E.centered_rms_xy./E.sim_p95_mrad;
E.rms_over_p95(E.sim_p95_mrad==0)=NaN;
E.bias_change_rms_mrad=zeros(ne,1);
E.max_swap_abs_mrad=nan(ne,1); E.swap_n=zeros(ne,1);
E.rms_x_mrad=zeros(ne,1); E.rms_y_mrad=zeros(ne,1);
E.max_fixed_abs_mrad=zeros(ne,1);
for j=1:ne
 a=M(k==j,:);
 E.bias_change_rms_mrad(j)=sqrt(mean(a.bias_dx_mrad.^2+a.bias_dy_mrad.^2));
 assert(abs(E.bias_change_rms_mrad(j)-E.centered_rms_xy(j)/(height(a)-1))<1e-8);
 E.max_fixed_abs_mrad(j)=max(abs(a.fixed_shift_mrad));
 E.rms_x_mrad(j)=sqrt(mean(a.res_x_mrad.^2));
 E.rms_y_mrad(j)=sqrt(mean(a.res_y_mrad.^2));
 v=a.swap_shift_mrad(isfinite(a.swap_shift_mrad)); E.swap_n(j)=numel(v);
 if ~isempty(v), E.max_swap_abs_mrad(j)=max(abs(v)); end
end
assert(all(E.max_fixed_abs_mrad(~E.path_fixed)<1e-8));
% Simultaneous omissions, changing only the support used for the means.
% Enumerate all combinations for this data set. Never prune to favourable ones.
S.swap_count=sum(E.swap_n);
S.max_swap_abs_mrad=max(abs(M.swap_shift_mrad),[],'omitnan');
S.fixed_rms_bound_mrad=norm(E.bias_change_rms_mrad(E.path_fixed))/2;
S.joint_fixed_rms_mrad=NaN; S.joint_global_rms_mrad=NaN;
S.joint_count=0; S.joint_min_mrad=NaN; S.joint_max_mrad=NaN;
S.joint_status="剩余配对数不足"; d.Joint=table();
if all(M.enough_after_omit)
 N=prod(E.n_fit);
 if N<=20000
  [d.Joint,vals]=combined(C,G,M,k,E,N,I,P);
  S.joint_count=N; S.joint_min_mrad=min(vals); S.joint_max_mrad=max(vals);
  S.joint_fixed_rms_mrad=sqrt(mean((d.Joint.fixed_mrad-t).^2));
  S.joint_global_rms_mrad=sqrt(mean((vals-t).^2));
  assert(S.joint_fixed_rms_mrad<=S.fixed_rms_bound_mrad+1e-9,'固定点对的偏置传播超出几何上界');
  S.joint_status="各接缝同时各退一对";
 else
  S.joint_status="组合超过两万，保留逐对分析";
 end
end
d.Draws=D; d.Summary=S; d.Seams=E; d.Pairs=M;
end

function v=diameter(c)
s=calc_relative_theta(table(c(:,1),c(:,2),'VariableNames',{'tx','ty'}));
v=s.xy;
end

function [J,vals]=combined(C,G,M,k,E,N,I,P)
% Mixed radix indices identify the omitted pair on every seam.
ne=height(E); dx=zeros(ne,N); dy=dx; ids=dx; step=1;
for j=1:ne
 ix=find(k==j); a=ix(1+mod(floor((0:N-1)/step),numel(ix)));
 ids(j,:)=reshape(M.match_id(a),1,[]);
 dx(j,:)=reshape(M.bias_dx_mrad(a),1,[]);
 dy(j,:)=reshape(M.bias_dy_mrad(a),1,[]);
 step=step*numel(ix);
end
vals=zeros(N,1); pinned=vals; oa=vals; ob=vals;
for b=1:256:N
 jj=b:min(N,b+255);
 X=C(:,1)-G*dx(:,jj); Y=C(:,2)-G*dy(:,jj);
 pinned(jj)=hypot(diff(X(I,:),1,1),diff(Y(I,:),1,1))'/2;
 best=-ones(1,numel(jj)); first=best; last=best;
 for i=1:size(C,1)-1
  sub=i+1:size(C,1);
  [v,h]=max((X(sub,:)-X(i,:)).^2+(Y(sub,:)-Y(i,:)).^2,[],1);
  change=v>best;
  first(change)=i; last(change)=i+h(change); best(change)=v(change);
 end
 vals(jj)=sqrt(best(:))/2; oa(jj)=P.obs(first); ob(jj)=P.obs(last);
end
assert(all(vals>=pinned-1e-9));
J=table(vals,pinned,oa,ob,'VariableNames',{'T_mrad','fixed_mrad','obs_a','obs_b'});
for j=1:ne, J.(sprintf('omit_match_edge_%d',E.edge(j)))=ids(j,:)'; end
end
