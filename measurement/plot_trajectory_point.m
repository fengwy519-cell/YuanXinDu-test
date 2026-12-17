function f=plot_trajectory_point(d,fov,id,out)
% Accept an audit struct or a path to audit.mat. Omit the key for a picker.
if ischar(d)||isstring(d), b=load(d,'d'); d=b.d; end
P=d.Points; f=[];
if nargin<3
 labels=string(compose('F%d / ID%d   %s    RMS %.3f px    %s',P.fov,P.id,P.type,P.linear_rms_px,P.qc_reason));
 labels(P.worst)="★ "+labels(P.worst);
 [i,ok]=listdlg('Name','圆心轨迹排查','PromptString','选择图案（★ 为原最大差点对）', ...
  'ListString',cellstr(labels),'SelectionMode','single','ListSize',[480 420]);
 if ~ok, return; end
 fov=P.fov(i); id=P.id(i);
end
i=find(P.fov==fov&P.id==id); assert(isscalar(i),'找不到指定图案');
visible='on'; if nargin>=4, visible='off'; end
f=figure('Color','w','Name','圆心轨迹分析','Visible',visible,'Position',[30 30 1320 850]);
if nargin>=4, guard=onCleanup(@()close(f)); end
measurement_plot_style(f);
t=d.Tracks(d.Tracks.fov==fov&d.Tracks.id==id,:);
sgtitle(sprintf('F%d / ID%d   %s    原拟合 %d 层    分析 %d 层    线性与二次拟合 RMS   %.3f / %.3f px', ...
 fov,id,char(P.type(i)),P.n_z_original(i),P.n_z(i),P.linear_rms_px(i),P.quadratic_rms_px(i)));
D=d.Neighbors; O=d.Overlap;
near=find((D.fov_a==fov&D.id_a==id&D.near_a)|(D.fov_b==fov&D.id_b==id&D.near_b));
[~,order]=sort(D.distance_mm(near)); near=near(order);
ov=find((O.fov_a==fov&O.id_a==id)|(O.fov_b==fov&O.id_b==id));
ov=ov(isfinite(O.delta_rms_px(ov)));
r=[t.rx_px t.ry_px]; peer=[t.peer_x_px t.peer_y_px]; after=[t.qrx_px t.qry_px];
raw=[t.raw_rx_px t.raw_ry_px];
lim=max([.02;abs(raw(:));abs(r(:));abs(peer(:));abs(after(:))],[],'omitnan')*1.16;
for j=1:2
 ax=char(87+j); subplot(3,2,j); hold on; grid on;
 plot(t.z,raw(:,j),'x--','DisplayName','筛帧前（含足量识别层）');
 plot(t.z,r(:,j),'o-','DisplayName','筛帧后、跨 Z 前');
 plot(t.z,peer(:,j),'s--','DisplayName','同场其他图案中位数');
 plot(t.z,after(:,j),'.-','DisplayName','筛帧后二次拟合残差');
 ylim([-lim lim]); title([ax ' 向轨迹残差与场内趋势']); finish();
 subplot(3,2,2+j); hold on; grid on;
 for k=near'
  sign=1; other=D.id_b(k);
  if D.id_b(k)==id, sign=-1; other=D.id_a(k); end
  plot(d.z,sign*d.neighbor_traces(:,4+j,k),'o-', ...
   'DisplayName',sprintf('减 ID%d（%d 层）',other,D.n_z(k)));
 end
 title([ax ' 向同帧近邻差分的线性拟合残差']); finish();
end
subplot(3,2,5); hold on; grid on;
for k=ov'
 sign=1; other=O.fov_b(k);
 if other==fov, sign=-1; other=O.fov_a(k); end
 plot(d.z,sign*d.overlap_traces(:,5,k),'o-','DisplayName',sprintf('减 F%d 的 X 分量',other));
 plot(d.z,sign*d.overlap_traces(:,6,k),'s--','DisplayName',sprintf('减 F%d 的 Y 分量',other));
end
title(['同名图案在两场的轨迹差异（' char(d.match_source) '）']); finish();
subplot(3,2,6); hold on; grid on; H=d.Thresholds;
if ~isempty(H)
 h=H(H.fov==fov&H.id==id&isfinite(H.delta_rms_px),:);
 if ~isempty(h)
  % Separate change of slope from change of nonlinearity.
  yyaxis left
  for name=unique(h.method)'
   a=sortrows(h(h.method==name,:),'dn');
   plot(a.dn,a.delta_rms_px,'o-','DisplayName',[char(name) ' 残差']);
  end
  xlabel('自动法偏置或固定阈值 (DN)'); ylabel('差分残差 RMS (px)');
  yyaxis right
  for name=unique(h.method)'
   a=sortrows(h(h.method==name,:),'dn');
   plot(a.dn,a.delta_theta_mrad,'s--','DisplayName',[char(name) ' 倾角差']);
  end
  ylabel('单点二维倾角差 (mrad)');
  title(sprintf('各候选与原设置 %s %+.0f DN 的轨迹差异',char(h.base_method(1)),h.base_dn(1)));
  legend('Location','best');
 else
  axis off; text(.1,.5,'阈值对照缺少共同有效层，见 Cache.csv');
 end
else
 axis off; text(.1,.5,'无阈值对照，见 Cache.csv');
end
if nargin>=4, export_measurement_png(f,fullfile(out,sprintf('F%d_ID%d.png',fov,id))); end
end

function finish()
if isempty(findobj(gca,'Type','line'))
 axis off; text(.1,.5,'无对应图案或共同有效层不足'); return
end
xlabel('扫描位置 Z (mm)'); ylabel('残差 (px)'); legend('Location','best','FontSize',9);
end
