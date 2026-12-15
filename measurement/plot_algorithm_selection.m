function plot_algorithm_selection(a,R)
C=a.ranking; best=a.best_candidate; D=a.pattern_details; F=a.fov_details;
fig=figure('Visible','off','Color','w','Position',[50 50 1200 720]);
methods=unique(C.threshold_method);
for panel=1:2
 subplot(2,2,panel); hold on;
 if panel==1, key='worst_FOV_SD90_px'; ttl='定位重复性：最差视场 SD90'; else, key='worst_FOV_RMS90_px'; ttl='外圆拟合质量：最差视场 RMS90'; end
 for k=1:numel(methods)
  t=sortrows(C(C.threshold_method==methods(k),:),'configured_DN');
  plot(t.configured_DN,t.(key),'-o','DisplayName',char(methods(k)));
  bad=~t.eligible; vals=t.(key); plot(t.configured_DN(bad),vals(bad),'rx','HandleVisibility','off');
 end
 if best.eligible, plot(best.configured_DN,best.(key),'kp','MarkerSize',12,'LineWidth',1.5,'HandleVisibility','off'); end
 grid on; xlabel('阈值偏置 / 固定阈值 (DN)'); ylabel('px'); title(ttl); legend('Location','best');
end
subplot(2,2,3); hold on; g=C.eligible; f=C.pareto;
scatter(C.worst_FOV_SD90_px(~g),C.worst_FOV_RMS90_px(~g),24,[.6 .6 .6],'x','DisplayName','不满足筛选条件');
scatter(C.worst_FOV_SD90_px(g),C.worst_FOV_RMS90_px(g),32,[.2 .45 .75],'filled','DisplayName','满足筛选条件');
scatter(C.worst_FOV_SD90_px(f),C.worst_FOV_RMS90_px(f),55,[.2 .65 .4],'o','LineWidth',1.5,'DisplayName','双指标非支配方案');
if best.eligible, plot(best.worst_FOV_SD90_px,best.worst_FOV_RMS90_px,'kp','MarkerSize',13,'DisplayName','推荐方案'); end
xlabel('最差视场 SD90 (px)'); ylabel('最差视场 RMS90 (px)'); grid on; title('定位重复性与外圆拟合质量'); legend('Location','best');
subplot(2,2,4); axis off; status='未满足推荐条件（仅供参考）';
if ~isempty(a.recommended_cfg), status='推荐方案（优先最小化定位SD）'; end
partial=partial_status_cn(a.partial_status);
if best.threshold_method=="fixed", rule='固定阈值'; else, rule='自动阈值偏置'; end
n=nnz(D.candidate==best.candidate); q=D(D.candidate==best.candidate,:);
text(.01,.98,{status, ...
 sprintf('Outer / %s / %s %.0f DN',char(best.threshold_method),rule,best.configured_DN), ...
 '以下指标均基于排名用共同有效完整圆数据：', ...
 sprintf('最差视场：SD90 %.4f px，RMS90 %.4f px',best.worst_FOV_SD90_px,best.worst_FOV_RMS90_px), ...
 sprintf('全局：SD90 %.4f px，RMS90 %.4f px',best.repeat_SD90_px,best.circle_RMS90_px), ...
 sprintf('全局未补偿 SD90：%.4f px',best.raw_SD90_px), ...
 sprintf('初筛有效 Pattern：%d/%d（%.1f%%）',nnz(q.available),n,100*best.available_fraction), ...
 sprintf('共同可比较 Pattern：%d/%d（%.1f%%）',nnz(q.compared),n,100*best.compared_fraction), ...
 sprintf('单视场最低可比较率：%.1f%%',100*best.min_FOV_compared_fraction), ...
 sprintf('部分圆验证：%s（偏差P90门限 %.3f px）',partial,a.options.partial_validation_limit_px)}, ...
 'FontSize',11,'VerticalAlignment','top','Interpreter','none');
apply_cn_font(fig);
saveas(fig,fullfile(a.output,'01_Algorithm_Selection.png')); close(fig);
fig=figure('Visible','off','Color','w','Position',[50 50 1250 850]);
t=a.selected_fovs; p=a.selected_patterns;
subplot(3,2,1); bar(t.repeat_SD90_px); set(gca,'XTick',1:height(t),'XTickLabel',cellstr(string(t.x_mm))); xlabel('视场 X 位置 (mm)'); ylabel('SD90 (px)'); grid on; title('选定参数：各视场定位重复性');
for k=1:height(t), if isfinite(t.repeat_SD90_px(k)), text(k,t.repeat_SD90_px(k),sprintf('%d/%d',t.n_valid(k),t.n_patterns(k)),'HorizontalAlignment','center','VerticalAlignment','bottom'); end; end
subplot(3,2,2); bar(t.circle_RMS90_px); set(gca,'XTick',1:height(t),'XTickLabel',cellstr(string(t.x_mm))); xlabel('视场 X 位置 (mm)'); ylabel('RMS90 (px)'); grid on; title('选定参数：各视场外圆拟合质量');
for panel=1:2
 ax=subplot(3,1,panel+1); hold on; gap=30; off=0; ticks=[]; labels={};
 if panel==1, key='repeat_SD_px'; ttl='各 Pattern 圆心定位 SD (px)'; else, key='circle_RMS90_px'; ttl='各 Pattern 外圆拟合 RMS90 (px)'; end
 for s=1:numel(R)
  q=p(p.fov==s,:); h=R{s}.image_size(1); w=R{s}.image_size(2); values=q.(key);
  rectangle('Position',[off+.5 .5 w h],'EdgeColor',[.5 .5 .5]); g=q.valid&isfinite(values);
  scatter(q.u_ref(g)+off,q.v_ref(g),40,values(g),'filled');
  scatter(q.u_ref(~g)+off,q.v_ref(~g),40,'kx');
  ticks(end+1)=off+w/2; labels{end+1}=sprintf('%+g',q.x_mm(1)); off=off+w+gap;
 end
 axis equal; set(ax,'YDir','reverse','XTick',ticks,'XTickLabel',labels); xlabel('视场 X 位置 (mm)，各视场独立展示，未拼接'); ylabel('V (px)'); colorbar; title([ttl '（×：自身有效数据不足或指标无效）']);
end
ss=a.selected_summary;
status='仅供参考'; if a.selected_status=="recommended", status='推荐参数'; end
partial='关闭'; if ss.partial_enabled, partial='开启'; end
if best.threshold_method=="fixed", rule='固定阈值'; else, rule='自动阈值偏置'; end
sgtitle(sprintf('%s自身有效数据 | Outer / %s / %s %.0f DN | 有效 Pattern %d/%d | 部分圆%s',status,char(best.threshold_method),rule,best.configured_DN,ss.n_valid,ss.n_patterns,partial),'Interpreter','none');
apply_cn_font(fig);
saveas(fig,fullfile(a.output,'02_Field_Quality.png')); close(fig);
end

function s=partial_status_cn(status)
switch string(status)
 case "passed", s='通过';
 case "failed", s='未通过';
 case "unavailable", s='无法执行';
 case "skipped", s='已跳过';
 case "not_run", s='未执行';
 otherwise, s=char(status);
end
end

function apply_cn_font(fig)
% Choose a locally installed CJK font; never assume one specific OS.
preferred={'Microsoft YaHei','Microsoft YaHei UI','SimHei','SimSun','PingFang SC','Heiti SC','Noto Sans CJK SC','Noto Sans SC','WenQuanYi Micro Hei','Arial Unicode MS'};
available=listfonts; font='';
for k=1:numel(preferred)
 ix=find(strcmpi(available,preferred{k}),1);
 if ~isempty(ix), font=available{ix}; break; end
end
if isempty(font)
 warning('No preferred Chinese font detected. Install a CJK font if the exported labels appear as boxes.');
else
 set(findall(fig,'-property','FontName'),'FontName',font);
end
end
