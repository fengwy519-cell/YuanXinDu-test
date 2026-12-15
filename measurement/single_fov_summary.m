function q=single_fov_summary(q,c)
% Per-axis repeatability and residual components are alternatives, not additive.
T=q.patterns; Z=q.zstats; F=q.frames; cfg=q.config; S=table();
T.u_frame_x_mrad=nan(height(T),1); T.u_frame_y_mrad=T.u_frame_x_mrad;
T.review_z=false(height(T),1);
for i=1:height(T)
 a=Z(Z.fov==T.fov(i)&Z.id==T.id(i),:);
 T.review_z(i)=any((a.z_flag&a.fit_used)|a.z_score>1&a.fit_used);
 a=a(a.fit_used,:); if height(a)<3, continue; end
 dz=a.z-mean(a.z); weights=dz/sum(dz.^2);
 % Exact for the signed axis permutations used by this acquisition.
 sigma=[a.sd_u a.sd_v]./sqrt(a.n);
 u=cfg.pixel_um*sqrt(sum((weights.*sigma).^2,1)*(cfg.R.^2)');
 T.u_frame_x_mrad(i)=u(1); T.u_frame_y_mrad(i)=u(2);
end
q.patterns=T;
q.valid=T(ismember([T.fov T.id],[q.valid.fov q.valid.id],'rows'),:);
q.relative_unmerged=q.relative; q.relative=calc_relative_theta(q.valid([],:));
for f=1:numel(cfg.x_mm)
 t=q.valid(q.valid.fov==f,:); s=calc_relative_theta(t);
 g=F(F.fov==f,:); pair=[NaN NaN]; U=NaN;
 if ~isempty(s.pair)
  pair=t.id(s.pair)'; pair=pair(:)';
  a=Z(Z.fov==f&Z.id==pair(1)&Z.fit_used,:);
  b=Z(Z.fov==f&Z.id==pair(2)&Z.fit_used,:);
  % Same Z support: paired residuals retain covariance of simultaneous motion.
  if isequal(a.z,b.z)&&s.xy>0
   E=([a.resid_u_after a.resid_v_after]-[b.resid_u_after b.resid_v_after])*cfg.R';
   B=[t.tx(s.pair) t.ty(s.pair)]; direction=(B(1,:)-B(2,:))'/(2*s.xy);
   U=cfg.pixel_um*norm(E*direction)/sqrt((height(a)-2)*sum((a.z-mean(a.z)).^2));
  end
 end
 jumps=size(unique([g.z(g.common_frame) g.frame(g.common_frame)],'rows'),1);
 shared=numel(unique(g.z(g.common_z)));
 S=[S;table(f,cfg.x_mm(f),nnz(T.fov==f),height(t),s.x,s.y,s.xy,pair(1),pair(2),U, ...
 jumps,nnz(g.local_flag),shared,nnz(T.fov==f&T.review_z), ...
 'VariableNames',{'fov','stage_x_mm','detected','qualified','rel_x_mrad','rel_y_mrad','rel_xy_mrad','id_a','id_b','U_pair_residual_k2_mrad','common_frames','local_flags','common_z_count','review_patterns'})];
end
q.single_fov=S;
if height(S)==1, q.relative=q.relative_unmerged; end
writetable(S,fullfile(q.output,'Summary.csv'));
if ~c.summary_plot, return; end
fig=figure('Visible','off','Color','w','Position',[100 100 1120 850]); measurement_plot_style(fig);
cleanup=onCleanup(@()close(fig));
for j=1:2
 subplot(3,1,j); hold on; grid on;
 for f=1:height(S)
  t=q.valid(q.valid.fov==f,:);
  if j==1, v=t.tx; lab='X'; else, v=t.ty; lab='Y'; end
  plot(t.x,v,'o','DisplayName',sprintf('F%d',f));
 end
 xlabel('视场位置 X (mm)'); ylabel([lab ' 方向倾角 (mrad)']);
 title([lab ' 方向主光线倾角分布（场间偏置补偿前）']); legend('Location','eastoutside');
end
subplot(3,1,3); hold on; grid on;
plot(S.fov,S.rel_xy_mrad,'ko','MarkerFaceColor','k');
ok=isfinite(S.U_pair_residual_k2_mrad);
if any(ok), errorbar(S.fov(ok),S.rel_xy_mrad(ok),S.U_pair_residual_k2_mrad(ok),'k.'); end
xticks(S.fov); xlabel('视场编号'); ylabel('二维相对远心度 (mrad)');
title('各视场相对远心度及其测量不确定度');
if any(ok), legend('相对远心度','最大角度差点对的残差型扩展不确定度 (k=2)','Location','best'); end
export_measurement_png(fig,fullfile(q.output,'Summary.png'));
end
