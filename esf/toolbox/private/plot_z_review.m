function plot_z_review(parent,d,onPosition,selected)
Z=d.Z; c=d.c; z=Z.z;
review_label(parent,[.02 .898 .97 .094],sprintf([ ...
 '每次留出一个 Z，用其余位置拟合直线，预测该处平均圆心。任一方向误差超过限值时，比值大于 1。\n' ...
 '候选 %d 个 Z    超限 %d    排除 %d    最终拟合 %d    帧组不合格 %d    有效但在窗口外 %d'], ...
 nnz(d.eligible),nnz(Z.z_score>1),nnz(d.removed),nnz(Z.fit_used), ...
 nnz(Z.frame_status~="ok"),nnz(~Z.in_focus_window&Z.frame_status=="ok")),'zCounts');
pad=.05*max(1,max(z)-min(z)); names='UV'; red=[.8 .15 .13]; blue=[.02 .34 .64];
for j=1:3
 ax=axes('Parent',parent,'Position',[.07+(j-1)*.321 .589 .246 .2], ...
  'FontSize',8,'Tag',sprintf('zTest%d',j));
 hold(ax,'on'); grid(ax,'on'); xlim(ax,[min(z)-pad max(z)+pad]);
 if j<3
  y=Z.pred_error(:,j); lim=Z.pred_limit(:,j);
  plot(ax,z,lim,'--s','Color',red,'MarkerSize',3);
  plot(ax,z,y,'-o','Color',blue,'MarkerSize',4);
  title(ax,[names(j) ' 预测误差与限值 (px)'],'FontSize',9);
 else
  y=Z.z_score;
  plot(ax,z,y,'o-','Color',blue,'MarkerSize',4);
  yline(ax,1,'--','Color',red,'Tag','zScoreLimit');
  ylim(ax,[0 1.15*max([1;y(isfinite(y))])]);
  title(ax,'两方向最大比值','FontSize',9);
 end
 mark=Z.z_score>1&Z.fit_used;
 plot(ax,z(mark),y(mark),'o','Color',[.95 .5 0],'MarkerSize',9,'LineWidth',1.7);
 plot(ax,z(d.removed),y(d.removed),'x','Color',red,'MarkerSize',9,'LineWidth',1.8);
 xline(ax,z(selected),':','Color',[0 .5 .36]); xlabel(ax,'Z (mm)');
 if ~any(isfinite(y)), text(ax,.5,.5,'无预测记录','Units','normalized','HorizontalAlignment','center'); end
 set(get(ax,'Children'),'HitTest','off','PickableParts','none');
 set(ax,'ButtonDownFcn',@choose,'PickableParts','all');
end
review_label(parent,[.02 .427 .965 .073], ...
 '蓝线 实测误差或比值    红虚线 限值    橙圈 超限保留    红叉 排除    绿线 当前 Z    点击行查看帧','zKey');
data=[review_numbers([z Z.n Z.pred_error(:,1) Z.pred_limit(:,1) Z.pred_error(:,2) Z.pred_limit(:,2) Z.z_score]) ...
 cellstr(Z.state) cellstr(Z.why)];
tbl=review_table(parent,[.018 .139 .964 .303],data, ...
 {'Z (mm)','帧数','U 误差','U 限值','V 误差','V 限值','比值','处理','原因'}, ...
 [53 43 62 62 62 62 58 98 267],'zDecisionTable');
set(tbl,'CellSelectionCallback',@visit);
rule=sprintf(['每轴取 %.3g px 与 %.3g 倍预测标准差中的较大值。至少 %d 个可用 Z 才检查。\n' ...
 '仅自动排除单个突出、非共同异常的内部位置，最大比值须达到次大值的 %g 倍。'], ...
 c.z_outlier_floor_px,c.z_outlier_k,max(5,c.min_z+1),c.z_outlier_dominance);
if ~c.z_outlier_enable, rule=[rule ' 本轮自动排除已关闭。']; end
review_label(parent,[.02 .012 .963 .113],rule,'zRule');
 function choose(ax,~)
  pt=get(ax,'CurrentPoint'); [~,ix]=min(abs(z-pt(1,1))); onPosition(ix);
 end
 function visit(~,event)
  if ~isempty(event.Indices), onPosition(event.Indices(1,1)); end
 end
end
