function P=plot_overlap_consistency(source)
% V0.8.5. Regenerate from saved fusion without rerunning measurement.
P=table();
if nargin<1||isempty(source)
 [file,path]=uigetfile('fusion.mat','Select fusion.mat');
 if isequal(file,0), return; end
 source=fullfile(path,file);
end
if isstruct(source)
 r=source; out=r.output;
else
 a=load(source,'r'); r=a.r; out=fileparts(char(source));
 if isempty(out), out=pwd; end
end
E=r.edges; P=r.pairs; B=r.bias;
if isfield(r,'overlap_observations')
 T=r.overlap_observations;
else
 path=fullfile(out,'cross_fov.mat');
 assert(isfile(path),'V0.8.4 requires cross_fov.mat next to fusion.mat');
 old=load(path,'r'); T=old.r.observations;
 assert(isequaln(old.r.matches.dtx,P.dtx)&&isequaln(old.r.matches.dty,P.dty),'Different measurement runs');
end
[ok,k]=ismember(T.fov,B.fov); assert(all(ok),'Missing FOV');
C=[T.tx-B.bias_x(k) T.ty-B.bias_y(k)];
[oa,a]=ismember(P.obs_a,T.obs); [ob,b]=ismember(P.obs_b,T.obs);
assert(all(oa&ob)&&all(T.id(a)==P.id_a&T.id(b)==P.id_b&T.fov(a)==P.fov_a&T.fov(b)==P.fov_b),'Pair ID mismatch');
P.ax_mrad=C(a,1); P.bx_mrad=C(b,1); P.ay_mrad=C(a,2); P.by_mrad=C(b,2);
P.post_xy_mrad=hypot(P.ax_mrad-P.bx_mrad,P.ay_mrad-P.by_mrad);
P.loo_xy_mrad=nan(height(P),1);
for j=1:height(E)
 ix=P.edge==E.edge(j)&P.sufficient; n=nnz(ix);
 assert(n==E.n_fit(j),'Unexpected support');
 if n>1
  D=[P.dtx(ix) P.dty(ix)]; d=(D-mean(D,1))*n/(n-1);
  P.loo_xy_mrad(ix)=hypot(d(:,1),d(:,2));
 end
end
writetable(P,fullfile(out,'Overlap_Consistency.csv'));
f=figure('Visible','off','Color','w','Position',[40 40 1350 950]);
guard=onCleanup(@()close(f));
titles={'A   Corrected X','B   Corrected Y','C   Remaining 2D difference'};
colors=[.86 .93 1;1 .93 .82]; ids=P.match_id; used=P.sufficient;
for j=1:3
 subplot(4,1,j); hold on; grid on;
 if j<3
  if j==1, u=P.ax_mrad; v=P.bx_mrad; else, u=P.ay_mrad; v=P.by_mrad; end
  names={'FOV A','FOV B'};
 else
  u=P.post_xy_mrad; v=P.loo_xy_mrad; names={'After correction','Leave-one-out'};
 end
 plot(ids(used),u(used),'o','Color',[0 .32 .68],'LineWidth',1.6,'DisplayName',names{1});
 plot(ids(used),v(used),'+','Color',[.85 .28 .03],'LineWidth',1.8,'MarkerSize',9,'DisplayName',names{2});
 if j==3, ylim([0 max([.01;u(isfinite(u));v(isfinite(v))])*1.2]); end
 yl=ylim; ylim(yl); xlim([.5 max(1,height(P))+.5]); xticks(ids);
 for i=1:height(E)
  z=ids(P.edge==E.edge(i)); if isempty(z), continue; end
  l=min(z)-.5; h=max(z)+.5;
  p=patch([l h h l],yl([1 1 2 2]),colors(1+mod(i,2),:),'EdgeColor','none','FaceAlpha',.4,'HandleVisibility','off');
  uistack(p,'bottom');
  if j==1, text(mean(z),yl(2),sprintf('F%d/F%d',E.fov_a(i),E.fov_b(i)),'HorizontalAlignment','center','VerticalAlignment','top'); end
 end
 if j==1, ylim([yl(1) yl(2)+.18*diff(yl)]); end
 if any(~used), plot(ids(~used),repmat(mean(yl),nnz(~used),1),'kx','DisplayName','Excluded (ID only)'); end
 ylabel('mrad'); title(titles{j}); legend('Location','eastoutside');
 if j==3, xlabel('Pair ID'); end
end
subplot(4,1,4); hold on; grid on;
bar(1:height(E),[E.shape_rel_xy E.max_loo_xy],'grouped');
yline(r.config.bias.max_shape_rel_mrad,'r--');
xticks(1:height(E)); xticklabels(compose('F%d/F%d (n=%d)',[E.fov_a E.fov_b E.n_fit]));
ylabel('mrad'); title('D   Shape gate applies only to half-diameter');
legend('Shape half-diameter','Max leave-one-out','Shape limit','Location','eastoutside');
sgtitle(sprintf('Overlap consistency | %s | %d / %d used',char(r.summary.status),nnz(used),height(P)),'Interpreter','none');
print(f,fullfile(out,'Overlap_Consistency.png'),'-dpng','-r160');
end
