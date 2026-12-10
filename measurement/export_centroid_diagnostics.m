function export_centroid_diagnostics(folder,id,c,U,V,m,sd,theta,rms,ok)
nz=numel(c.z_mm); U=reshape(U,nz,[]); V=reshape(V,nz,[]);
z=c.z_mm(:); iz=find(z==0,1); origin=m(iz,:);
if any(~isfinite(origin))
 j=find(all(isfinite(m),2),1); if isempty(j), origin=[0 0]; else, origin=m(j,:); end
 ref='fallback reference (Z=0 unavailable)';
else, ref='Z=0 mean'; end
good=all(isfinite(m),2); state='FAIL'; if ok, state='PASS'; end
if c.export_fit_plots
 fig=figure('Visible','off','Color','w','Position',[100 100 850 650]); guard=onCleanup(@()close(fig));
 data={U,V}; names={'u','v'};
 for k=1:2
  subplot(2,1,k); hold on; grid on;
  scatter(repmat(z,1,size(U,2)),data{k}-origin(k),12,[.65 .65 .65],'filled');
  errorbar(z,m(:,k)-origin(k),sd(:,k),'bo','MarkerFaceColor','b');
  if nnz(good)>=max(3,c.min_z)
   B=[ones(nnz(good),1),z(good)]\m(good,k);
   plot(z,B(1)+B(2)*z-origin(k),'r-');
  end
  xlabel('Z (mm)'); ylabel(sprintf('Delta %s (px)',names{k}));
  title(sprintf('Pattern %d | %s | RMS %.4g px | %s',id,state,rms(k),ref));
 end
 sgtitle(sprintf('Global tilt X %.4g, Y %.4g mrad | error bars: frame SD',theta));
 saveas(fig,fullfile(folder,sprintf('Pattern_%03d_fit.png',id))); clear guard
end
if c.export_centroid_trajectory
 fig=figure('Visible','off','Color','w'); guard=onCleanup(@()close(fig));
 hold on; grid on; colors=parula(nz);
 for j=1:nz
  scatter(U(j,:)-origin(1),V(j,:)-origin(2),18,colors(j,:),'filled');
  if good(j), plot(m(j,1)-origin(1),m(j,2)-origin(2),'o','Color',colors(j,:),'MarkerSize',9,'LineWidth',1.5); end
 end
 plot(m(:,1)-origin(1),m(:,2)-origin(2),'k--');
 colormap(colors); cb=colorbar; caxis([0.5 nz+0.5]); cb.Ticks=1:nz; cb.TickLabels=cellstr(num2str(z)); cb.Label.String='Z (mm)';
 axis equal; xlabel('Delta u (px)'); ylabel('Delta v (px)');
 title(sprintf('Pattern %d | %s | %s',id,state,ref));
 saveas(fig,fullfile(folder,sprintf('Pattern_%03d_trajectory.png',id))); clear guard
end
end
