function plot_field_fusion(x,b,E)
T=x.observations; M=x.matches; Q=x.pair_zstats; out=x.output;
f=figure('Visible','off','Color','w','Position',[50 50 1200 750]);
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
legend('Location','eastoutside'); xlabel('Field X (mm)'); ylabel('Y (mm)');
title('Matches numbered by pair ID (see PairAudit.csv)');
subplot(2,1,2); hold on; grid on;
plot(M.match_id,M.distance_mm,'ko'); yline(x.config.match_tol_mm,'r--');
xlabel('Pair ID'); ylabel('Separation (mm)');
saveas(f,fullfile(out,'Match_Map.png')); clf(f);
for j=1:height(E)
 for ax=1:2
  subplot(2,height(E),(ax-1)*height(E)+j); hold on; grid on;
  for i=find(M.edge==E.edge(j)&M.sufficient)'
   t=Q(Q.match_id==i,:); y=t.delta_x_px;
   if ax==2, y=t.delta_y_px; end
   plot(t.z,y,'-o','MarkerSize',3);
  end
  title(sprintf('F%d - F%d | n=%d',E.fov_a(j),E.fov_b(j),E.n_fit(j)));
  if ax==1, ylabel('Centered X (px)'); else, ylabel('Centered Y (px)'); end
  xlabel('Z (mm)');
 end
end
saveas(f,fullfile(out,'Overlap_Z.png')); clf(f);
P=b.dedup;
for ax=1:2
 subplot(2,1,ax); hold on; grid on;
 if ax==1, v=P.tx_raw; u=P.tx_corrected; label='X'; else, v=P.ty_raw; u=P.ty_corrected; label='Y'; end
 plot(P.x,v,'ko','DisplayName','Raw');
 if b.summary.connected, plot(P.x,u,'b+','DisplayName','Candidate correction'); end
 legend('Location','eastoutside'); ylabel([label ' (mrad)']); xlabel('Field X (mm)');
 title('Same deduplicated points | diagnostic only');
end
saveas(f,fullfile(out,'Angle_Comparison.png'));
end