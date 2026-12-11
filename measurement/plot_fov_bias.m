function plot_fov_bias(out,r,A,B)
P=r.dedup; M=r.matches; E=r.edges; F=r.bias;
fig=figure('Visible','off','Color','w','Position',[100 100 1100 700]);
for k=1:2
 subplot(2,1,k); hold on; grid on;
 if k==1, a=P.tx_raw; b=P.tx_corrected; label='X'; else, a=P.ty_raw; b=P.ty_corrected; label='Y'; end
 scatter(P.x,a,20,'filled','DisplayName','Raw apparent tilt');
 scatter(P.x,b,25,'DisplayName','Corrected relative-reference tilt');
 xlabel('X (mm)'); ylabel([label ' tilt (mrad)']); legend('Location','best');
end
sgtitle('Candidate bias correction: same deduplicated observations');
saveas(fig,fullfile(out,'Global_Before_After.png')); close(fig);
fig=figure('Visible','off','Color','w'); bar(F.fov,[F.bias_x F.bias_y]); grid on; xlabel('FOV'); ylabel('Estimated bias (mrad)'); legend('X','Y'); title('Relative to reference FOV');
saveas(fig,fullfile(out,'FOV_Bias.png')); close(fig);
fig=figure('Visible','off','Color','w'); bar(E.edge,[E.rel_A_xy E.rel_B_xy E.shape_rel_xy]); grid on; xlabel('Overlap edge'); ylabel('Relative tilt (mrad)'); legend('A','B','Shape mismatch'); title('Identical matched points; singleton = unavailable');
saveas(fig,fullfile(out,'Overlap_Relative.png')); close(fig);
for j=1:height(E)
 ix=find(M.edge==E.edge(j)&M.usable); if isempty(ix), continue; end
 fig=figure('Visible','off','Color','w','Position',[100 100 900 650]);
 for k=1:2
  if k==1, a=A.tx(ix); b=B.tx(ix); label='X'; else, a=A.ty(ix); b=B.ty(ix); label='Y'; end
  subplot(2,2,k); plot(a,'-o'); hold on; plot(b,'-s'); grid on; ylabel([label ' tilt (mrad)']); xlabel('Matched point'); legend('A','B');
  subplot(2,2,k+2); if numel(ix)>=2, plot(a-mean(a),'-o'); hold on; plot(b-mean(b),'-s'); else, text(.1,.5,'Single pair: shape unavailable','Units','normalized'); end
  grid on; ylabel([label ' centered (mrad)']); xlabel('Matched point');
 end
 sgtitle(sprintf('Edge %d | %s',E.edge(j),char(E.status(j))),'Interpreter','none');
 saveas(fig,fullfile(out,sprintf('Edge_%02d_Overlap.png',E.edge(j)))); close(fig);
end
end
