function plot_field_fusion(x,b,E)
T=x.observations; M=x.matches; Q=x.pair_zstats; out=x.output;
f=figure('Visible','off','Color','w','Position',[50 50 1450 820]); measurement_plot_style(f);
guard=onCleanup(@()close(f));
subplot(2,1,1); hold on; grid on;
for j=1:height(E)+1
 t=T(T.fov==j,:); plot(t.x,t.y,'o','DisplayName',sprintf('F%d',j));
end
for i=1:height(M)
 t=T([M.obs_a(i) M.obs_b(i)],:);
 plot(t.x,t.y,'k-','HandleVisibility','off');
 text(mean(t.x),mean(t.y),sprintf('  %d',i),'FontSize',8);
end
legend('Location','eastoutside'); xlabel('视场位置 X (mm)'); ylabel('视场位置 Y (mm)');
title('全视场标定图案分布及重合图案配对编号');
subplot(2,1,2); hold on; grid on;
plot(M.match_id,M.distance_mm,'ko'); yline(x.config.match_tol_mm,'r--','匹配容差');
title('同名图案的空间位置偏差'); xlabel('配对编号'); ylabel('匹配距离 (mm)');
export_measurement_png(f,fullfile(out,'Match_Map.png')); clf(f);
for j=1:height(E)
 for ax=1:2
  subplot(2,height(E),(ax-1)*height(E)+j); hold on; grid on;
  for i=find(M.edge==E.edge(j)&M.sufficient)'
   t=Q(Q.match_id==i,:); y=t.delta_x_px;
   if ax==2, y=t.delta_y_px; end
   plot(t.z,y,'-o','MarkerSize',3);
  end
  title(sprintf('F%d - F%d | n=%d',E.fov_a(j),E.fov_b(j),E.n_fit(j)));
  if ax==1, ylabel('X 位移差（去均值） (px)'); else, ylabel('Y 位移差（去均值） (px)'); end
  xlabel('离焦量 Z (mm)');
 end
end
sgtitle('相邻视场同名图案的中心位移差随离焦量的变化');
export_measurement_png(f,fullfile(out,'Overlap_Z.png')); clf(f);
P=b.dedup;
for ax=1:2
 subplot(2,1,ax); hold on; grid on;
 if ax==1, v=P.tx_raw; u=P.tx_corrected; label='X'; else, v=P.ty_raw; u=P.ty_corrected; label='Y'; end
 plot(P.x,v,'ko','DisplayName','补偿前');
 if b.summary.connected, plot(P.x,u,'b+','DisplayName','补偿后'); end
 legend('Location','eastoutside'); ylabel([label ' 方向倾角 (mrad)']); xlabel('视场位置 X (mm)');
 title([label ' 方向主光线倾角的场间偏置补偿前后对比']);
end
export_measurement_png(f,fullfile(out,'Angle_Comparison.png'));
end