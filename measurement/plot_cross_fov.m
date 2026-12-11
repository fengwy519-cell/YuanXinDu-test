function plot_cross_fov(out,T,G,M,D)
fig=figure('Visible','off','Color','w','Position',[50 50 1400 550]); hold on; axis equal; grid on;
colors=lines(height(G));
for f=1:height(G)
 q=G(f,:); rectangle('Position',[q.xmin q.ymin q.xmax-q.xmin q.ymax-q.ymin],'EdgeColor',colors(f,:),'LineStyle','--');
 a=T(T.fov==q.fov,:); scatter(a.x,a.y,30,colors(f,:),'filled','DisplayName',sprintf('FOV %d X=%g',q.fov,q.stage_x_mm));
 for j=1:height(a), text(a.x(j),a.y(j),sprintf(' %d:%d',a.fov(j),a.id(j)),'FontSize',7,'Color',colors(f,:)); end
end
for j=1:height(M)
 a=T(M.obs_a(j),:); b=T(M.obs_b(j),:); plot([a.x b.x],[a.y b.y],'k-','HandleVisibility','off');
end
xlabel('X (mm)'); ylabel('Y (mm)'); title('Nominal mapped observations and candidate matches'); legend('Location','bestoutside');
saveas(fig,fullfile(out,'Match_Map.png')); close(fig);
if ~isempty(M)
 fig=figure('Visible','off','Color','w','Position',[100 100 950 550]);
 subplot(2,1,1); bar([M.dtx M.dty]); xlabel('Match ID'); ylabel('Tilt difference (mrad)'); legend('X','Y'); grid on;
 subplot(2,1,2); scatter(M.edge,M.distance_mm,25,'filled'); xlabel('Overlap edge'); ylabel('Match distance (mm)'); grid on;
 saveas(fig,fullfile(out,'Overlap_Consistency.png')); close(fig);
end
if ~isempty(D)
 fig=figure('Visible','off','Color','w'); scatter(D.x,D.tx,20,'filled'); hold on; scatter(D.x,D.ty,20,'filled'); grid on;
 xlabel('X (mm)'); ylabel('Tilt (mrad)'); legend('X','Y'); title('Candidate deduplicated field'); saveas(fig,fullfile(out,'Global_Tilt.png')); close(fig);
end
end
