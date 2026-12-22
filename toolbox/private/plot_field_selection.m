function A=plot_field_selection(source)
% Rebuild from a confirmed fusion.mat without refitting or changing selection.
A=[];
if nargin==0
 [name,root]=uigetfile('fusion.mat','选择确认融合结果');
 if isequal(name,0), return; end
 source=fullfile(root,name);
end
if isstruct(source), r=source; out=r.output;
else
 b=load(source,'r'); r=b.r; out=fileparts(char(source));
 if isempty(out), out=pwd; end
end
assert(r.summary.ready,'请选择已确认且通过融合核验的 fusion.mat');
T=r.overlap_observations; M=r.report.sensitivity; P=r.report.points; W=r.report.worst;
A=field_selection_table(r);
writetable(A,fullfile(out,'PatternSelection.csv'));
if isstruct(source)&&~r.config.plots, return; end
ids=unique(T.fov); n=numel(ids); cols=min(n,7); rows=ceil(n/cols);
h=590+260*rows;
f=figure('Visible','off','Color','w','Position',[30 30 1700 h]);
guard=onCleanup(@()close(f)); pal=measurement_plot_style(f);
ax=axes(f,'Position',[.055 (h-394)/h .91 325/h]); hold(ax,'on');
colors=draw_field_map(ax,T,A,M,P,W,pal);
title(ax,'全视场主光线相对倾角与重合图案配对编号','FontSize',15);
note=@(y,s) annotation(f,'textbox',[.015 1-y/h .97 32/h],'String',s, ...
 'EdgeColor','none','HorizontalAlignment','center','FontSize',12,'Interpreter','none');
note(460,sprintf('最大角度差点对（红框）    F%d-P%d  (%+.2f, %+.2f) mm      F%d-P%d  (%+.2f, %+.2f) mm      二维角度差 %.4f mrad', ...
 W.fov(1),W.id(1),W.x(1),W.y(1),W.fov(2),W.id(2),W.x(2),W.y(2),2*r.summary.relative_xy_mrad));
note(508,sprintf('各视场图案编号与取舍    实心圆：采用 %d    空心圆：重合去重 %d    红叉：单场未通过 %d    灰三角：范围外 %d    橙色方框：人工排除 %d', ...
 nnz(A.in_result),nnz(A.status=="重合去重"),nnz(A.status=="单场未通过"),nnz(A.status=="范围外"),nnz(A.status=="人工排除")));
for j=1:n
 k=T.fov==ids(j); col=mod(j-1,cols); row=floor((j-1)/cols);
 ax=axes(f,'Position',[.03+.96*col/cols (h-746-260*row)/h .84/cols 181/h]);
 hold(ax,'on'); grid(ax,'on'); c=colors(find(k,1),:);
 for i=find(k)'
  switch A.status(i)
   case "采用", plot(ax,T.x(i),T.y(i),'o','Color',c,'MarkerFaceColor',c);
   case "重合去重", plot(ax,T.x(i),T.y(i),'o','Color',c);
   case "人工排除", plot(ax,T.x(i),T.y(i),'s','Color',[.95 .42 0],'MarkerSize',9);
   case "范围外", plot(ax,T.x(i),T.y(i),'^','Color',[.4 .4 .4]);
   otherwise, plot(ax,T.x(i),T.y(i),'x','Color',[.78 .12 .13],'LineWidth',1.5);
  end
  if A.max_pair(i), plot(ax,T.x(i),T.y(i),'rs','MarkerSize',12); end
  text(ax,T.x(i),T.y(i),sprintf('  %d',T.id(i)),'FontSize',9);
 end
 dx=max(1,max(T.x(k))-min(T.x(k))); dy=max(1,max(T.y)-min(T.y));
 xlim(ax,[min(T.x(k))-.1*dx max(T.x(k))+.27*dx]); ylim(ax,[min(T.y)-.1*dy max(T.y)+.1*dy]);
 title(ax,sprintf('F%d   %d / %d',ids(j),nnz(k&A.in_result),nnz(k)),'Color',c);
 set(ax,'FontSize',9);
end
note(h-5,'上图箭头表示相对全场均值的倾角偏差     下图数字为场内图案编号，横纵坐标为 X、Y（mm）');
export_measurement_png(f,fullfile(out,'FieldSelection.png'));
end
