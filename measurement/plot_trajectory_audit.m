function plot_trajectory_audit(d)
P=d.Points; C=d.Common;
f=figure('Visible','off','Color','w','Position',[30 30 1340 840]);
guard=onCleanup(@()close(f)); measurement_plot_style(f);
sgtitle('圆心轨迹非线性与场内差异');
for j=1:2
 subplot(2,2,j); hold on; grid on;
 for k=unique(C.fov)'
  t=C(C.fov==k,:); y=t.median_x_px; if j==2, y=t.median_y_px; end
  plot(t.z,y,'o-','DisplayName',sprintf('F%d',k));
 end
 xlabel('扫描位置 Z (mm)'); ylabel('线性拟合残差中位数 (px)');
 title([char(87+j) ' 向各视场的公共变化趋势']); legend('Location','eastoutside');
end
subplot(2,2,3); hold on; grid on;
k=P.analyzed&isfinite(P.near_delta_rms_px);
compare(P,k,P.near_delta_rms_px);
xlabel('单图案线性拟合残差 RMS (px)'); ylabel('近邻差分残差 RMS 中位数 (px)');
title('单图案与同帧近邻的非线性比较');
subplot(2,2,4); hold on; grid on;
if any(isfinite(P.max_threshold_delta_px))
 compare(P,isfinite(P.max_threshold_delta_px),P.max_threshold_delta_px);
 ylabel('各候选相对原设置的差分残差 RMS 最大值 (px)');
 title('同一图案的阈值敏感性');
else
 compare(P,P.analyzed,P.quadratic_rms_px);
 ylabel('二次拟合残差 RMS (px)'); title('线性拟合与二次拟合的残差比较');
end
xlabel('单图案线性拟合残差 RMS (px)');
export_measurement_png(f,fullfile(d.output,'Overview.png'));
clf(f); measurement_plot_style(f);
sgtitle('全视场圆心轨迹二次项的空间分布');
for j=1:2
 subplot(2,1,j); hold on; grid on;
 val=P.cx_px_mm2; if j==2, val=P.cy_px_mm2; end
 m=max([abs(val(isfinite(val)));1e-10]);
 plot(P.x(~P.analyzed),P.y(~P.analyzed),'+','Color',[.6 .6 .6],'DisplayName','有效层不足');
 for g=1:2
  k=P.analyzed&(P.ok==(g==1)); mark={'o','d'}; label={'单场通过','单场未通过'};
  if ~any(k), continue; end
  scatter(P.x(k),P.y(k),65,val(k),mark{g},'filled','MarkerEdgeColor',[.2 .2 .2],'DisplayName',label{g});
 end
 plot(P.x(P.worst),P.y(P.worst),'ks','MarkerSize',14,'DisplayName','原最大差点对');
 b=linspace(0,1,128)'; colormap(gca,[.1+.9*b .35+.65*b .75+.25*b;1-.22*b 1-.82*b 1-.9*b]);
 caxis([-m m]); cb=colorbar; ylabel(cb,'二次项系数 (px/mm²)');
 xlabel('视场位置 X (mm)'); ylabel('视场位置 Y (mm)'); title([char(87+j) ' 向轨迹二次项系数']);
 legend('Location','eastoutside');
end
export_measurement_png(f,fullfile(d.output,'Curvature.png'));
end

function compare(P,k,y)
if ~any(k), axis off; text(.15,.5,'共同有效数据不足'); return; end
for i=1:2
 j=k&(P.ok==(i==1)); mark={'o','d'}; labels={'单场通过','单场未通过'};
 if ~any(j), continue; end
 plot(P.linear_rms_px(j),y(j),mark{i},'DisplayName',labels{i});
end
[~,order]=sort(y(k),'descend'); ix=find(k); ix=ix(order(1:min(3,end)));
ix=unique([ix;find(P.worst&k)]);
for i=ix'
 text(P.linear_rms_px(i),y(i),sprintf(' F%d/%d',P.fov(i),P.id(i)),'FontSize',9);
end
xlim([0 max([P.linear_rms_px(k);.001])*1.25]);
legend('Location','best');
end
