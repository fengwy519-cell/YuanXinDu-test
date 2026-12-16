function plot_pattern_trajectory(parent,d,jumpToZ,selected)
% All coordinates are in sensor pixels. Click any axis to inspect that Z.
Z=d.Z; F=d.F; z=Z.z; use=Z.fit_used; p=d.P;
blue=[0 .33 .61]; amber=[.91 .46 .04]; red=[.78 .16 .13];
label(.944,d.summary,blue);
label(.888,'浅灰点 单帧圆心     蓝点 参与拟合     橙圈 标记保留     红叉 未拟合均值     点击任意 Z 查看逐帧数据',[.2 .25 .32]);
pad=max(.01,.045*(max(z)-min(z))); limits=[min(z)-pad max(z)+pad];
axesNames='UV';
for a=1:2
 left=.085+.495*(a-1);
 ax=chart([left .614 .388 .216],sprintf('trajectory%d',a));
 plot(ax,F.z,d.cloud(:,a),'.','Color',[.67 .73 .8],'MarkerSize',7);
 plot(ax,z(use),d.line(use,a),'-','Color',blue,'LineWidth',1.5);
 plot(ax,z(use),d.mean(use,a),'o','MarkerSize',4,'Color',blue,'MarkerFaceColor',blue);
 flagged=Z.review&use;
 plot(ax,z(flagged),d.mean(flagged,a),'o','Color',amber,'MarkerSize',9);
 plot(ax,z(~use),d.mean(~use,a),'x','Color',red,'MarkerSize',8);
 ylabel(ax,[axesNames(a) ' 相对位移 (px)']);
 title(ax,[axesNames(a) ' 方向圆心轨迹与线性拟合'],'FontSize',10);
 finish(ax);
 ax=chart([left .303 .388 .18],sprintf('residual%d',a));
 plot(ax,limits,[0 0],'-','Color',[.73 .76 .8]);
 plot(ax,z,d.before(:,a),'s--','MarkerSize',5,'Color',[.55 .58 .63]);
 plot(ax,z(use),d.after(use,a),'o-','MarkerSize',4,'Color',blue,'MarkerFaceColor',blue);
 plot(ax,z(~use),d.before(~use,a),'x','Color',red,'MarkerSize',8);
 v=[d.before(:,a);d.after(:,a)]; bound=1.2*max([.005;abs(v(isfinite(v)))]);
 ylim(ax,[-bound bound]); xlabel(ax,'Z (mm)'); ylabel(ax,[axesNames(a) ' 残差 (px)']);
 title(ax,'跨 Z 筛选前（灰）与筛选后（蓝）','FontSize',10);
 finish(ax);
end
label(.141,sprintf('圆心轨迹线性拟合 RMS (U, V)  %s px     同 Z 最大 SD (U, V)  %s px', ...
 pair([p.rms_u p.rms_v]),pair([p.max_sd_u p.max_sd_v])),blue);
label(.079,sprintf('单点标准不确定度 (X, Y)    帧间重复性  %s mrad    轨迹残差  %s mrad', ...
 pair(d.u_frame),pair(d.u_residual)),blue);
label(.014,'两项按 k = 1 对照，不相加。全场条件扩展不确定度另由融合模型计算。',[.35 .39 .44]);
 function ax=chart(pos,tag)
  ax=axes('Parent',parent,'Units','normalized','Position',pos,'Tag',tag,'FontSize',9);
  hold(ax,'on'); grid(ax,'on');
 end
 function finish(ax)
  xlim(ax,limits);
  y=ylim(ax); line(ax,z(selected)*[1 1],y,'LineStyle',':','Color',[0 .56 .46],'LineWidth',1.4);
  set(get(ax,'Children'),'HitTest','off','PickableParts','none');
  set(ax,'ButtonDownFcn',@choose,'PickableParts','all');
 end
 function choose(ax,~)
  xy=get(ax,'CurrentPoint'); [~,i]=min(abs(z-xy(1,1)));
  jumpToZ(i);
 end
 function label(bottom,str,color)
  uicontrol(parent,'Style','text','Units','normalized','Position',[.005 bottom .99 .05], ...
   'String',str,'BackgroundColor','w','ForegroundColor',color,'FontSize',9);
 end
end

function s=pair(values)
parts=compose("%.3f",values(:)); parts(~isfinite(values))="—";
s=sprintf('(%s, %s)',char(parts(1)),char(parts(2)));
end
