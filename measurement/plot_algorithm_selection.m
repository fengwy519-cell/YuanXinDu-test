function plot_algorithm_selection(a,R)
C=a.ranking; best=a.best_candidate; D=a.pattern_details; F=a.fov_details;
fig=figure('Visible','off','Color','w','Position',[50 50 1200 720]);
methods=unique(C.threshold_method);
for panel=1:2
 subplot(2,2,panel); hold on;
 if panel==1, key='worst_FOV_SD90_px'; ttl='Repeatability: worst FOV SD90'; else, key='worst_FOV_RMS90_px'; ttl='Circle geometry: worst FOV RMS90'; end
 for k=1:numel(methods)
  t=sortrows(C(C.threshold_method==methods(k),:),'configured_DN');
  plot(t.configured_DN,t.(key),'-o','DisplayName',char(methods(k)));
  bad=~t.eligible; vals=t.(key); plot(t.configured_DN(bad),vals(bad),'rx','HandleVisibility','off');
 end
 if best.eligible, plot(best.configured_DN,best.(key),'kp','MarkerSize',12,'LineWidth',1.5,'HandleVisibility','off'); end
 grid on; xlabel('Configured threshold (DN)'); ylabel('px'); title(ttl); legend('Location','best');
end
subplot(2,2,3); hold on; g=C.eligible; f=C.pareto;
scatter(C.worst_FOV_SD90_px(~g),C.worst_FOV_RMS90_px(~g),24,[.6 .6 .6],'x','DisplayName','Ineligible');
scatter(C.worst_FOV_SD90_px(g),C.worst_FOV_RMS90_px(g),32,[.2 .45 .75],'filled','DisplayName','Eligible');
scatter(C.worst_FOV_SD90_px(f),C.worst_FOV_RMS90_px(f),55,[.2 .65 .4],'o','LineWidth',1.5,'DisplayName','Pareto');
if best.eligible, plot(best.worst_FOV_SD90_px,best.worst_FOV_RMS90_px,'kp','MarkerSize',13,'DisplayName','Recommended'); end
xlabel('Worst FOV SD90 (px)'); ylabel('Worst FOV RMS90 (px)'); grid on; title('Independent objectives'); legend('Location','best');
subplot(2,2,4); axis off; status='EXPLORATORY - no recommendation'; if ~isempty(a.recommended_cfg), status='RECOMMENDED (SD priority)'; end
text(.02,.94,{status,sprintf('Outer / %s / DN %.0f',char(best.threshold_method),best.configured_DN),sprintf('Worst FOV SD90 %.4f px | RMS90 %.4f px',best.worst_FOV_SD90_px,best.worst_FOV_RMS90_px),sprintf('Global SD90 %.4f px | RMS90 %.4f px',best.repeat_SD90_px,best.circle_RMS90_px),sprintf('Raw SD90 %.4f px',best.raw_SD90_px),sprintf('Available %.1f%% | compared %.1f%%',100*best.available_fraction,100*best.compared_fraction),sprintf('Min FOV compared %.1f%%',100*best.min_FOV_compared_fraction),['Partial validation: ' char(a.partial_status)]},'FontSize',12,'VerticalAlignment','top','Interpreter','none');
saveas(fig,fullfile(a.output,'01_Algorithm_Selection.png')); close(fig);
fig=figure('Visible','off','Color','w','Position',[50 50 1250 850]);
t=a.selected_fovs; p=a.selected_patterns;
subplot(3,2,1); bar(t.repeat_SD90_px); set(gca,'XTick',1:height(t),'XTickLabel',cellstr(string(t.x_mm))); xlabel('FOV X (mm)'); ylabel('SD90 (px)'); grid on; title('Selected setting: field SD90');
for k=1:height(t), if isfinite(t.repeat_SD90_px(k)), text(k,t.repeat_SD90_px(k),sprintf('%d/%d',t.n_valid(k),t.n_patterns(k)),'HorizontalAlignment','center','VerticalAlignment','bottom'); end; end
subplot(3,2,2); bar(t.circle_RMS90_px); set(gca,'XTick',1:height(t),'XTickLabel',cellstr(string(t.x_mm))); xlabel('FOV X (mm)'); ylabel('RMS90 (px)'); grid on; title('Selected setting: field RMS90');
for panel=1:2
 ax=subplot(3,1,panel+1); hold on; gap=30; off=0; ticks=[]; labels={};
 if panel==1, key='repeat_SD_px'; ttl='Pattern repeatability SD (px)'; else, key='circle_RMS90_px'; ttl='Pattern circle RMS90 (px)'; end
 for s=1:numel(R)
  q=p(p.fov==s,:); h=R{s}.image_size(1); w=R{s}.image_size(2); values=q.(key);
  rectangle('Position',[off+.5 .5 w h],'EdgeColor',[.5 .5 .5]); g=q.valid&isfinite(values);
  scatter(q.u_ref(g)+off,q.v_ref(g),40,values(g),'filled');
  scatter(q.u_ref(~g)+off,q.v_ref(~g),40,'kx');
  ticks(end+1)=off+w/2; labels{end+1}=sprintf('%+g',q.x_mm(1)); off=off+w+gap;
 end
 axis equal; set(ax,'YDir','reverse','XTick',ticks,'XTickLabel',labels); xlabel('FOV X (mm), adjacent panels not stitched'); ylabel('V (px)'); colorbar; title([ttl ' (x = insufficient valid data)']);
end
ss=a.selected_summary;
status=upper(char(a.selected_status));
sgtitle(sprintf('%s | Outer / %s / DN %.0f | valid %d/%d | partial enabled %d',status,char(best.threshold_method),best.configured_DN,ss.n_valid,ss.n_patterns,ss.partial_enabled),'Interpreter','none');
saveas(fig,fullfile(a.output,'02_Field_Quality.png')); close(fig);
end
