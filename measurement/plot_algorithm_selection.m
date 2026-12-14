function plot_algorithm_selection(a,R)
C=a.ranking; best=a.best_candidate; D=a.pattern_details; F=a.fov_details;
fig=figure('Visible','off','Color','w','Position',[50 50 1200 720]); 
subplot(2,2,1); n=min(8,height(C)); T=C(1:n,:); barh(T.worst_FOV_CQI90_px); set(gca,'YDir','reverse','YTick',1:n,'YTickLabel',cellstr(T.threshold_method+" "+string(T.configured_DN))); xlabel('Worst FOV CQI90 (px)'); grid on; title('Candidate ranking (lower is better)');
subplot(2,2,2); hold on; methods=unique(C.threshold_method);
for k=1:numel(methods)
 t=sortrows(C(C.threshold_method==methods(k),:),'configured_DN');
 plot(t.configured_DN,t.worst_FOV_CQI90_px,'-o','DisplayName',char(methods(k)));
 bad=~t.eligible; plot(t.configured_DN(bad),t.worst_FOV_CQI90_px(bad),'rx','HandleVisibility','off');
end
grid on; xlabel('Configured threshold DN'); ylabel('Worst FOV CQI90 (px)'); title('Threshold scan (x = ineligible)'); legend('Location','best');
subplot(2,2,3);
b=bar([best.raw_SD90_px,best.repeat_SD90_px,best.threshold_D90_px/sqrt(3)],.55);
set(gca,'XTick',1:3,'XTickLabel',{'Raw SD','Corrected SD','D90 / sqrt(3)'}); ylabel('px'); grid on;
title('CQI components (raw SD is reference only)');
subplot(2,2,4); axis off; status='EXPLORATORY - no recommendation';
if ~isempty(a.recommended_cfg), status='RECOMMENDED'; end
partial=char(a.partial_status);
text(.02,.94,{status,sprintf('Outer / %s / DN %.0f',char(best.threshold_method),best.configured_DN),sprintf('CQI90 %.4f px | worst %.4f px',best.CQI90_px,best.worst_FOV_CQI90_px),sprintf('Available %.1f%% | compared %.1f%%',100*best.available_fraction,100*best.compared_fraction),sprintf('Min FOV compared %.1f%%',100*best.min_FOV_compared_fraction),sprintf('Circle RMS90 %.4f px (QC only)',best.circle_RMS90_px),['Partial validation: ' partial]},'FontSize',12,'VerticalAlignment','top','Interpreter','none');
saveas(fig,fullfile(a.output,'01_Algorithm_Selection.png')); close(fig);
fig=figure('Visible','off','Color','w','Position',[50 50 1250 780]);
t=F(F.candidate==best.candidate,:); p=D(D.candidate==best.candidate,:);
subplot(3,1,1); bar(t.CQI90_px); set(gca,'XTick',1:height(t),'XTickLabel',cellstr(string(t.x_mm))); xlabel('FOV X (mm)'); ylabel('CQI90 (px)'); grid on; title('Best candidate: field quality');
ax=subplot(3,1,2); hold on; gap=30; off=0; ticks=[]; labels={};
for s=1:numel(R)
 q=p(p.fov==s,:); h=R{s}.image_size(1); w=R{s}.image_size(2);
 rectangle('Position',[off+.5 .5 w h],'EdgeColor',[.5 .5 .5]); g=q.compared&isfinite(q.CQI_px);
 scatter(q.u_ref(g)+off,q.v_ref(g),40,q.CQI_px(g),'filled');
 scatter(q.u_ref(~g)+off,q.v_ref(~g),40,'kx');
 ticks(end+1)=off+w/2; labels{end+1}=sprintf('%+g',q.x_mm(1)); off=off+w+gap;
end
axis equal; set(ax,'YDir','reverse','XTick',ticks,'XTickLabel',labels); xlabel('FOV X (mm), adjacent panels not stitched'); ylabel('V (px)'); colorbar; title('Pattern CQI (x = not comparable)');
subplot(3,1,3); axis off; q=p; val=q.CQI_px; val(~q.compared) = Inf; [~,ix]=sort(val,'descend'); q=q(ix(1:min(5,height(q))),:);
lines={'Review first: FOV X / Pattern ID / CQI (px) / common coverage / reason'};
for k=1:height(q), lines{end+1}=sprintf('%+g mm / P%d / %.4f / %.1f%% / %s',q.x_mm(k),q.id(k),q.CQI_px(k),100*q.comparison_coverage(k),char(q.comparison_reason(k))); end
text(.02,.95,lines,'VerticalAlignment','top','FontSize',12);
saveas(fig,fullfile(a.output,'02_Field_Quality.png')); close(fig);
end
