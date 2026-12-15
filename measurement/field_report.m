function report=field_report(q,x,b,S,c)
% Conditional propagation with frozen detection, matches, Z masks and representatives.
if ~isfield(c,'draws'), c.draws=5000; end
if ~isfield(c,'seed'), c.seed=519; end
assert(isscalar(c.draws)&&isfinite(c.draws)&&c.draws>=100&&c.draws==fix(c.draws),'Invalid simulation size');
P=b.dedup; T=x.observations; M=b.matches; E=b.edges; H=b.bias_edge_map;
n=height(P); no=height(T); ne=height(E); nz=numel(q.config.z_mm);
assert(isequal(T.obs,(1:no)')&&isequal(b.bias.fov,(1:height(b.bias))'),'Observation order mismatch');
% D averages signed differences. L propagates each observation exactly once.
D=zeros(ne,no); choose=zeros(n,no);
choose(sub2ind([n no],(1:n)',P.obs))=1;
for j=1:ne
 k=find(M.edge==E.edge(j)&M.usable);
 assert(~isempty(k),'Incomplete chain');
 for i=k'
  D(j,M.obs_a(i))=D(j,M.obs_a(i))+1/numel(k);
  D(j,M.obs_b(i))=D(j,M.obs_b(i))-1/numel(k);
 end
end
L=choose-H(P.fov,:)*D;
raw=[T.tx T.ty]; raw(~T.ok,:)=0;
C=L*raw;
assert(norm(C-[P.tx_corrected P.ty_corrected],'fro')<1e-8,'Bias propagation mismatch');
P.tx=C(:,1); P.ty=C(:,2);
P.rel_tx=P.tx-mean(P.tx); P.rel_ty=P.ty-mean(P.ty);
s=calc_relative_theta(P); pair=s.pair;
P.worst=false(n,1); P.worst(pair)=true;
% Refit residuals on the actual support. One random multiplier per FOV and Z.
Z=q.zstats; X=zeros(no,nz*size(H,1)); Y=X;
for i=reshape(find(any(L~=0,1)),1,[])
 t=Z(Z.fov==T.fov(i)&Z.id==T.id(i)&Z.fit_used,:);
 [ok,iz]=ismember(t.z,q.config.z_mm(:)); assert(all(ok)&&height(t)>=3);
 dz=t.z-mean(t.z); ss=sum(dz.^2); w=dz/ss;
 h=1/height(t)+dz.^2/ss; assert(all(h<1));
 u=[t.u t.v]; e=u-mean(u,1)-dz*(w'*u);
 J=q.config.pixel_um*cos(raw(i,:)/1000).^2;
 a=(w./sqrt(1-h)).*(e*q.config.R').*J;
 col=(T.fov(i)-1)*nz+iz; X(i,col)=a(:,1)'; Y(i,col)=a(:,2)';
end
X=L*X; Y=L*Y;
P.u_x_mrad=sqrt(sum(X.^2,2)); P.u_y_mrad=sqrt(sum(Y.^2,2));
P.u_rel_x_mrad=sqrt(sum((X-mean(X,1)).^2,2)); P.u_rel_y_mrad=sqrt(sum((Y-mean(Y,1)).^2,2));
d=C(pair(1),:)-C(pair(2),:); fixed=NaN;
if norm(d)>0
 g=d/norm(d); fixed=norm(g(1)*diff(X(pair,:),1,1)+g(2)*diff(Y(pair,:),1,1))/2;
end
% Redetermine the maximum pair in every draw, including ties and near ties.
stream=RandStream('mt19937ar','Seed',c.seed);
G=randn(stream,size(X,2),c.draws);
A=C(:,1)+X*G; B=C(:,2)+Y*G;
best=-ones(1,c.draws); same=false(1,c.draws);
for i=1:n-1
 ix=i+1:n;
 [v,j]=max((A(ix,:)-A(i,:)).^2+(B(ix,:)-B(i,:)).^2,[],1);
 change=v>best; best(change)=v(change);
 same(change)=(i==pair(1))&(i+j(change)==pair(2));
end
draw=sqrt(best)/2;
% Sensitivity to omitting one match. No independent RSS addition.
M.omit_rel_xy_mrad=nan(height(M),1);
for j=1:ne
 k=find(M.edge==E.edge(j)&M.usable);
 if numel(k)<2, continue; end
 for i=k'
  delta=(D(j,:)*raw-(raw(M.obs_a(i),:)-raw(M.obs_b(i),:)))/(numel(k)-1);
  v=C-H(P.fov,j)*delta;
  z=calc_relative_theta(table(v(:,1),v(:,2),'VariableNames',{'tx','ty'}));
  M.omit_rel_xy_mrad(i)=z.xy;
 end
end
R=S(:,{'status','ready','dedup_count','raw_rel_xy','corrected_rel_x','corrected_rel_y','corrected_rel_xy','relative_xy_mrad'});
R.excluded_pairs=S.excluded_pairs; R.excluded_points=S.excluded_points;
R.x_min_mm=min(P.x); R.x_max_mm=max(P.x); R.y_min_mm=min(P.y); R.y_max_mm=max(P.y);
R.mean_x_mrad=mean(P.tx); R.mean_y_mrad=mean(P.ty);
R.fov_a=P.fov(pair(1)); R.id_a=P.id(pair(1)); R.fov_b=P.fov(pair(2)); R.id_b=P.id(pair(2));
R.u_fixed_mrad=fixed; R.u_cond_mrad=std(draw,0); R.U_cond_k2_mrad=2*R.u_cond_mrad;
R.same_pair_fraction=mean(same); R.draw_mean_shift_mrad=mean(draw)-s.xy;
R.max_omit_shift_mrad=max(abs(M.omit_rel_xy_mrad-s.xy),[],'omitnan');
R.complete_budget=false;
report=struct('summary',R,'points',P,'worst',P(pair,:),'sensitivity',M,'L',L,'draws_mrad',draw,'seed',c.seed);
out=x.output;
writetable(R,fullfile(out,'Measurement.csv')); writetable(P,fullfile(out,'FieldPoints.csv'));
writetable(P(pair,:),fullfile(out,'WorstPair.csv')); writetable(M,fullfile(out,'Sensitivity.csv'));
if ~c.plots, return; end
f=figure('Visible','off','Color','w','Position',[50 50 1100 800]); measurement_plot_style(f); guard=onCleanup(@()close(f));
for j=1:2
 subplot(3,1,j); hold on; grid on;
 if j==1, v=P.rel_tx; err=P.u_rel_x_mrad; label='X'; else, v=P.rel_ty; err=P.u_rel_y_mrad; label='Y'; end
 errorbar(P.x,v,2*err,'o','LineStyle','none'); plot(P.x(pair),v(pair),'rs','MarkerSize',10);
 ylabel([label ' 方向相对倾角 (mrad)']); xlabel('视场位置 X (mm)');
 title([label ' 方向主光线倾角相对全场均值的偏差']);
 if j==1, legend('单点条件扩展不确定度 (k=2)','最大角度差点对','Location','best'); end
end
subplot(3,1,3); hold on; grid on;
quiver(P.x,P.y,P.rel_tx,P.rel_ty,0.6); plot(P.x(pair),P.y(pair),'rs','MarkerSize',10);
xlabel('视场位置 X (mm)'); ylabel('视场位置 Y (mm)'); title('全视场主光线倾角矢量分布（去均值，箭长按比例缩放）');
if R.ready
 sgtitle(sprintf('全视场相对远心度 %.4f mrad    条件扩展不确定度 %.4f mrad (k=2)',s.xy,R.U_cond_k2_mrad));
else
 sgtitle('场间偏置模型下的倾角分布估计');
end
export_measurement_png(f,fullfile(out,'FieldResult.png'));
end

