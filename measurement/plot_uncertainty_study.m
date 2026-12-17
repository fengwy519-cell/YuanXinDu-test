function plot_uncertainty_study(d)
% Common units on each axis. Invalid trials are left blank.
f=figure('Visible','off','Color','w','Position',[50 50 1130 740]);
clean=onCleanup(@()close(f)); pal=measurement_plot_style(f);
S=d.Summary;
switch d.mode
 case "diagnose"
  sgtitle(sprintf('全视场相对远心度 %.4f mrad    条件扩展不确定度 %.4f mrad（k = 2）', ...
   S.relative_xy_mrad,S.U_cond_k2_mrad));
  E=d.Seams; H=d.ZProfile;
  subplot(2,2,1); bar([E.centered_rms_xy E.sim_p95_mrad],'grouped'); grid on;
  if height(E)==1
   cla; bar(1:2,[E.centered_rms_xy E.sim_p95_mrad]);
   xticks([1 2]); xticklabels({'实测','模拟第 95 百分位'});
  else
   xticks(1:height(E)); xticklabels(compose('F%d/F%d',E.fov_a,E.fov_b));
   legend('实测','模拟第 95 百分位','Location','best');
  end
  ylabel('均方根 (mrad)'); title('重合图案的角度差相对接缝均值的散布');
  for j=1:2
   subplot(2,2,j+2); hold on; grid on;
   for i=unique(H.fov)'
    t=H(H.fov==i,:); y=t.median_x_px; v=t.sd_x_px;
    if j==2, y=t.median_y_px; v=t.sd_y_px; end
    errorbar(t.z_mm,y,v,'o-','DisplayName',sprintf('F%d',i));
   end
   xlabel('扫描位置 Z (mm)'); ylabel('拟合残差 (px)');
   title([char(87+j) ' 向残差中位数与图案间标准差']);
   if j==2, legend('Location','eastoutside'); end
  end
  subplot(2,2,2); axis off; w=d.Window;
  detail="缩窗不可比  "+w.reason(2);
  if w.valid(2)
   detail=string(sprintf('缩窗后 T  %.4f mrad    变化 %+.4f mrad',w.T_mrad(2),w.delta_T_mrad(2)));
  end
  lines=[string(sprintf('条件模拟中间 95%% 范围  [%.4f, %.4f] mrad',S.p025_mrad,S.p975_mrad)); ...
   string(sprintf('最大差点对保持率  %.1f%%',100*S.same_pair_fraction)); ...
   string(sprintf('模拟均值与实测之差  %+.4f mrad',S.draw_mean_shift_mrad)); ...
   string(sprintf('超过模拟参考值的接缝  %d / %d',S.review_seams,height(E)));detail];
  text(.01,.55,cellstr(lines),'FontSize',12,'Interpreter','none');
 case "threshold"
  caption='阈值设置对全视场相对远心度的影响';
  if isfield(d,'Target'), caption=sprintf('阈值设置与第 %d 对图案参与偏置估计对全场结果的影响',d.Target.match_id); end
  sgtitle(caption);
  V=d.Settings; subplot(2,1,1); hold on; grid on;
  for j=1:height(S)
   plot(1:2,[S.T_A_mrad(j) S.T_B_mrad(j)],'o-','MarkerSize',8,'DisplayName',char(S.pair_state(j)));
  end
  xticks([1 2]); xlim([.65 2.35]); xticklabels(compose('%s  %+.0f DN',V.method,V.dn));
  ylabel('全场 T (mrad)'); legend('Location','eastoutside');
  title(sprintf('中值滤波窗口 %d px     两种设置共用有效帧、Z 位置和代表点',V.median_px(1)));
  subplot(2,1,2); axis off;
  for j=1:height(d.Cells)
   a=d.Cells(j,:); result=a.reason;
   if a.valid, result=string(sprintf('T = %.4f mrad',a.T_mrad)); end
   text(.06,1-.15*j,char(a.scheme+"    "+a.pair_state+"    "+result),'Interpreter','none','FontSize',12);
  end
  for j=1:height(S)
   msg='不可比';
   if S.comparable(j), msg=sprintf('B 减 A   %+.4f mrad',S.delta_T_mrad(j)); end
   text(.06,.26-.11*j,[char(S.pair_state(j)) '    ' msg],'Color',pal(1,:),'FontSize',12);
  end
 case "repeat"
  sgtitle('全视场独立重扫的测量结果与重复性');
  A=d.Runs; subplot(2,1,1); hold on; grid on;
  plot(A.run(A.comparable),A.T_mrad(A.comparable),'o','MarkerSize',8);
  plot(A.run(~A.comparable),A.T_mrad(~A.comparable),'rx','MarkerSize',9);
  xticks(A.run); xlim([.5 height(A)+.5]); xlabel('独立采集轮次'); ylabel('全场 T (mrad)');
  title(char(S.status));
  subplot(2,1,2); bar(A.run,A.u_cond_mrad); grid on;
  xticks(A.run); xlabel('独立采集轮次'); ylabel('标准不确定度 (mrad)');
  if all(A.comparable)
   yline(S.s_T_mrad,'--','重扫标准差','LineWidth',1.5,'Color',pal(2,:));
   title(sprintf('单轮条件标准不确定度与重扫标准差    s = %.4f mrad',S.s_T_mrad));
  else
   title('单轮条件标准不确定度（缺失或不可比轮次见 Runs.csv）');
  end
end
export_measurement_png(f,fullfile(d.output,'Overview.png'));
end
