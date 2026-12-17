function plot_pattern_trajectory(parent,d,jumpToZ,selected)
% All coordinates are in sensor pixels. Click any axis to inspect that Z.
Z=d.Z; F=d.F; z=Z.z; use=Z.fit_used; p=d.P;
blue=[0 .33 .61]; amber=[.91 .46 .04]; red=[.78 .16 .13];
label(.944,d.summary,blue);
label(.888,'灰点 单帧圆心     蓝点 拟合均值     橙圈 待查保留     红叉 排除的 Z     灰三角 窗口外     绿线 当前 Z',[.2 .25 .32]);
compare=any(d.removed);
if compare
 note=sprintf('跨 Z 排除 %d 个位置    灰方块 排除前    蓝圆点 重新拟合后',nnz(d.removed));
elseif ~any(isfinite(d.after(:)))
 note='有效位置不足，无法显示线性拟合残差';
else
 note='跨 Z 排除 0 个位置，前后残差重合，仅显示蓝线';
end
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
 plot(ax,z(d.removed),d.mean(d.removed,a),'x','Color',red,'MarkerSize',9,'LineWidth',1.6);
 plot(ax,z(~Z.in_focus_window),d.mean(~Z.in_focus_window,a),'^','Color',[.45 .45 .45]);
 ylabel(ax,[axesNames(a) ' 相对位移 (px)']);
 title(ax,[axesNames(a) ' 方向圆心轨迹与线性拟合'],'FontSize',10);
 finish(ax);
 ax=chart([left .303 .388 .18],sprintf('residual%d',a));
 plot(ax,limits,[0 0],'-','Color',[.73 .76 .8]);
 if compare
  plot(ax,z,d.before(:,a),'s--','MarkerSize',8,'Color',[.45 .47 .52],'Tag','beforeResidual');
 end
 plot(ax,z(use),d.after(use,a),'o-','MarkerSize',4,'Color',blue,'MarkerFaceColor',blue);
 plot(ax,z(d.removed),d.before(d.removed,a),'x','Color',red,'MarkerSize',10,'LineWidth',1.8);
 v=[d.before(:,a);d.after(:,a)]; bound=1.2*max([.005;abs(v(isfinite(v)))]);
 ylim(ax,[-bound bound]); xlabel(ax,'Z (mm)'); ylabel(ax,[axesNames(a) ' 残差 (px)']);
 title(ax,[axesNames(a) ' 方向圆心轨迹拟合残差'],'FontSize',10);
 finish(ax);
end
h=review_label(parent,[.025 .133 .96 .059],note,'zDecision'); set(h,'FontWeight','bold');
review_label(parent,[.025 .075 .96 .055],sprintf('轨迹 RMS (U, V)   筛选前 %s   最终 %s px    单场限值 %.4g px / 轴', ...
 pair([p.rms_u_before_z p.rms_v_before_z]),pair([p.rms_u p.rms_v]),d.c.max_resid_px),'rmsChange');
review_label(parent,[.025 .004 .96 .066],sprintf('Z %+.3g mm    %s    %s', ...
 z(selected),char(Z.state(selected)),char(Z.why(selected))),'zExplanation');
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
