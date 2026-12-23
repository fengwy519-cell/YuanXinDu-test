function write_esf_report(d)
% UTF-8 standalone report, embedded figures and one photographable summary.
S=d.Summary; E=d.Seams; P=d.Points; W=d.Winners; R=d.Reference;
labels=compose('F%d/F%d',[E.fov_a E.fov_b]);
title1=sprintf('全场相对远心度 %.4f mrad    条件扩展不确定度 %.4f mrad（k = 2）',S.relative_xy_mrad,S.U_cond_k2_mrad);
sample=sprintf('%d 个代表点    X / Y 跨度 %.2f / %.2f mm    最大差点对 F%d/ID%d 与 F%d/ID%d', ...
 S.points,S.span_x,S.span_y,S.fov_a,S.id_a,S.fov_b,S.id_b);
stats=sprintf('u = %.5f mrad    %d 次模拟    实测最大差点对保持率 %.1f%%    模拟均值偏移 %+.4f mrad', ...
 S.u_cond_mrad,S.draws,100*S.same_pair_fraction,S.draw_mean_shift_mrad);
interval=sprintf('模拟中间 95%% 范围 [%.4f, %.4f] mrad    逐对退出偏置估计的最大影响 %.4f mrad', ...
 S.p025_mrad,S.p975_mrad,S.max_omit_shift_mrad);
f=page(); guard=onCleanup(@()close(f));
ax=axes('Parent',f,'Position',[0 0 1 1],'Visible','off'); xlim(ax,[0 1]); ylim(ax,[0 1]); hold(ax,'on');
put(ax,.035,.95,title1,19); put(ax,.035,.885,sample,14);
put(ax,.035,.83,stats,13); put(ax,.035,.775,interval,13);
put(ax,.035,.69,'接缝倾角散布（mrad）',15);
put(ax,.035,.635,'视场          对数       实测 RMS       模拟 P95       复核',12);
put(ax,.55,.69,'模拟中最大差点对的出现频率',15);
for k=1:min(height(E),8)
 a=E(k,:); tag=''; if a.review, tag='超出'; end
 y=.635-.044*k; put(ax,.035,y,labels(k),12); put(ax,.147,y,sprintf('%d',a.n_fit),12);
 put(ax,.23,y,sprintf('%.4f',a.centered_rms_xy),12); put(ax,.35,y,sprintf('%.4f',a.sim_p95_mrad),12);
 if ~isempty(tag), put(ax,.445,y,tag,12); end
end
for k=1:min(8,height(W))
 a=W(k,:);
 put(ax,.55,.65-.044*k,sprintf('%d    F%d/ID%d  与  F%d/ID%d       %.2f%%', ...
  k,a.fov_a,a.id_a,a.fov_b,a.id_b,100*a.fraction),12);
end
if d.direct_esf
 put(ax,.035,.243,'ESF 参考面敏感性（mrad）',14);
else
 put(ax,.035,.243,'参考面与共同点对照（mrad）',14);
end
put(ax,.035,.194,sprintf('二次轨迹导数    零面 %.4f     场间焦移 %.4f     局部最锐面 %.4f    （NaN 表示未通过）',R.T_mrad),12);
for j=1:height(d.Comparison)
 put(ax,.035,.194-.048*j,control(d.Comparison(j,:)),11);
end
put(ax,.035,.039,sprintf('ESF · %s     %s     超出模拟参考值的接缝 %d / %d',d.seed_label,char(S.result),S.review_seams,height(E)),12);
export_measurement_png(f,fullfile(d.output,'01_Summary.png')); clear guard
f=page(); guard=onCleanup(@()close(f));
panels=gobjects(3,1);
for j=1:2
 panels(j)=subplot(3,1,j); hold on; grid on;
 if j==1, v=P.rel_tx; u=P.u_rel_x_mrad; axisName='X';
 else, v=P.rel_ty; u=P.u_rel_y_mrad; axisName='Y'; end
 errorbar(P.x,v,2*u,'o','LineStyle','none','MarkerSize',4);
 plot(P.x(P.worst),v(P.worst),'rs','MarkerSize',10);
 ylabel('相对倾角 (mrad)'); xlabel('视场位置 X (mm)');
 title([axisName ' 方向主光线倾角相对全场均值的偏差']);
 if j==1, legend('单点条件扩展不确定度 (k = 2)','最大差点对','Location','best'); end
end
panels(3)=subplot(3,1,3); field_vectors(panels(3),P,P(P.worst,:),d.Observations);
title('全场主光线倾角矢量相对均值的偏差');
sgtitle(title1);
align_field_axes(panels);
export_measurement_png(f,fullfile(d.output,'02_Field.png')); clear guard
f=page(); guard=onCleanup(@()close(f));
subplot(2,2,1); bar([E.centered_rms_xy E.sim_p95_mrad]); grid on;
xticks(1:height(E)); xticklabels(labels); ylabel('二维均方根 (mrad)');
title('重合图案倾角差相对接缝均值的散布'); legend('实测','模拟第 95 百分位','Location','best');
subplot(2,2,2); histogram(d.Draws.T_mrad,35,'Normalization','probability'); hold on
xline(S.relative_xy_mrad,'r-','LineWidth',1.5);
xline(S.p025_mrad,'k--'); xline(S.p975_mrad,'k--');
xlabel('相对远心度 (mrad)'); ylabel('概率'); title('条件模拟分布与实测值');
legend('模拟','实测','中间 95% 范围边界','Location','best');
subplot(2,2,3);
k=1:min(7,height(W)); barh(100*W.fraction(k)); yticks(k);
yticklabels(compose('F%d/%d  F%d/%d',[W.fov_a(k) W.id_a(k) W.fov_b(k) W.id_b(k)]));
set(gca,'YDir','reverse'); xlabel('出现频率 (%)'); title('最大差点对的出现频率'); grid on
subplot(2,2,4);
bar(d.FocusOffsets.dz_mm); xticks(1:height(E)); xticklabels(labels);
ylabel('最锐位置差 (mm)'); title('同名图案最锐位置差的中位数（前场减后场）'); grid on
sgtitle('视场拼接、极值稳定性与焦面变化');
export_measurement_png(f,fullfile(d.output,'03_Uncertainty.png')); clear guard
lines=plot_esf_review(d);
html=fullfile(d.output,'Report.html');
fid=fopen(html,'w','n','UTF-8'); assert(fid>=0,'报告文件无法写入'); guard=onCleanup(@()fclose(fid));
fprintf(fid,'%s', ['<!DOCTYPE html><html lang="zh-CN"><meta charset="UTF-8"><title>全视场相对远心度测量报告</title>' ...
 '<style>body{max-width:940px;margin:2em auto;color:#173349;font:16px/1.55 "Microsoft YaHei",sans-serif}' ...
 'h1,h2{color:#064c70;margin:0.6em 0}p{margin:.5em 0}table{border-collapse:collapse;width:100%;font-size:.91em}' ...
 'th,td{border-bottom:1px solid #bbcfd7;text-align:center;padding:.26em}th{background:#edf4f7}img{width:100%}' ...
 '@page{size:A4;margin:15mm}@media print{body{margin:0;font-size:10pt}section{break-before:page}tr,img{break-inside:avoid}}</style><body>']);
fprintf(fid,'<h1>全视场相对远心度测量与不确定度评定</h1><h2>%s</h2><p>%s</p>',title1,sample);
fprintf(fid,'<p>相机沿光轴扫描，像元 %.4g μm。%d 个视场，每场 %d 层，每层采集 %d 帧。Z 范围 %.3g 至 %.3g mm。</p>', ...
 S.pixel_um,height(E)+1,numel(d.extent_z),S.nframe,min(d.extent_z),max(d.extent_z));
fprintf(fid,['<p>逐帧拟合外圆的径向边缘扩散函数，以一阶谐波恢复圆心。对有效层的圆心均值作等权线性拟合，' ...
 '按像元尺寸与坐标方向换算倾角。扣除重合图案估计的视场偏置并去重，最大二维角度差 %.5f mrad 的一半为 T。</p>'],2*S.relative_xy_mrad);
embed(fid,d.output,'02_Field.png');
fprintf(fid,'<p>图 1　单点误差棒表示相对于场均值的条件扩展不确定度。红框标出最大差点对，矢量图内标有角度比例尺。</p>');
fprintf(fid,'<h2>单次扫描不确定度</h2><p>%s</p><p>%s</p>',stats,interval);
fprintf(fid,['<p>固定帧、有效层、配对与代表点，按杠杆修正和斜率权重传播二维轨迹残差。同场同层共用一个正态乘子，' ...
 '每轮更新偏置并重选极值点对。模拟标准差为条件 u，U = 2u。模拟分位范围与 ±2u 分列。独立重扫及标定等分量未计入。</p>']);
fprintf(fid,'<section><h2>接缝一致性与极值稳定性</h2>');
embed(fid,d.output,'03_Uncertainty.png');
fprintf(fid,'<p>图 2　%u 条接缝的实测散布超过 ESF 自身模拟第 95 百分位。该参考值用于复核接缝模型。</p>',S.review_seams);
fprintf(fid,'<table><tr><th>接缝</th><th>偏置配对</th><th>实测 RMS<br>mrad</th><th>模拟 P95<br>mrad</th><th>焦移配对</th><th>焦移中位数<br>mm</th><th>结论</th></tr>');
for j=1:height(E)
 a=E(j,:); b=d.FocusOffsets(j,:); tag='范围内'; if a.review, tag='需复核'; end
 fprintf(fid,'<tr><td>%s</td><td>%d</td><td>%.4f</td><td>%.4f</td><td>%d</td><td>%.4f</td><td>%s</td></tr>', ...
 char(labels(j)),a.n_fit,a.centered_rms_xy,a.sim_p95_mrad,b.n,b.dz_mm,tag);
end
fprintf(fid,'</table><p>接缝散布取配对倾角差减去接缝均值后的二维均方根。最锐位置差使用具备两侧焦面估计的空间配对。</p></section>');
fprintf(fid,'<section><h2>极值选择与接缝影响</h2>');
for i=1:3, fprintf(fid,'<p>%s</p>',char(lines(i))); end
fprintf(fid,['<p>每轮同时记录实测最大差点对的半差和全场最大半差，两者之差给出重新选择的增量。' ...
 '该增量已包含在模拟分布内。保留实测 T，模拟中间 95%% 范围描述追加扰动后结果的分布。</p>']);
fprintf(fid,['<table><tr><th>接缝</th><th>X / Y 残差 RMS</th><th>实测点对跨缝</th><th>模拟跨缝比例</th>' ...
 '<th>偏置变化 RMS</th><th>退出一对<br>最大 |ΔT|</th><th>切换代表<br>最大 |ΔT|</th></tr>']);
for i=1:height(E)
 a=E(i,:); cross='否'; if a.path_fixed, cross='是'; end
 swap='—'; if a.swap_n>0, swap=sprintf('%.4f',a.max_swap_abs_mrad); end
 omit='—'; if all(d.Pairs.enough_after_omit(d.Pairs.edge==a.edge)), omit=sprintf('%.4f',a.max_omit_abs_mrad); end
 fprintf(fid,['<tr><td>%s</td><td>%.4f / %.4f</td><td>%s</td><td>%.1f%%</td>' ...
  '<td>%.4f</td><td>%s</td><td>%s</td></tr>'],char(labels(i)),a.rms_x_mrad,a.rms_y_mrad, ...
  cross,100*a.path_fraction,a.bias_change_rms_mrad,omit,swap);
end
fprintf(fid,['</table><p>角度单位为 mrad。跨缝表示最大差点对分居接缝两侧。同侧点对的公共偏置相消。' ...
 '逐对退出仅改变偏置估计，偏置变化 RMS 取每次退出后偏置变化矢量的均方根。' ...
 '切换代表则固定偏置，每次只改变一个同名图案的来源。两项对照均重新搜索最大差点对。</p>']);
for i=4:5, fprintf(fid,'<p>%s</p>',char(lines(i))); end
fprintf(fid,['<p>上述对照量化现有配对和代表点选择的影响，保留全部合格物理图案。' ...
 '接缝去均值散布无法识别整条接缝的共同偏差。单扫数据不足以将该散布作为独立系统分量合成，报告保留条件评定。</p></section>']);
fprintf(fid,'<section><h2>定位方法与参考面</h2><table><tr><th>定位法</th><th>代表点数</th><th>T (mrad)</th><th>条件 U (mrad)</th><th>最大差点对</th></tr>');
A=d.Methods;
for j=find(ismember(A.method,["二值外圆","ESF","M0 原算法","M6c 独立半高","扩散函数"]) & A.valid)'
 a=A(j,:);
 fprintf(fid,'<tr><td>%s</td><td>%d</td><td>%.4f</td><td>%.4f</td><td>%s</td></tr>',char(a.method),a.points,a.T,a.U,char(a.worst));
end
if d.direct_esf
 fprintf(fid,'</table><p>%s。中值滤波窗口为 %d（1 表示关闭）。</p>',d.seed_label,d.config.denoise_median_size);
 if isfield(d.config,'esf_passes')&&d.config.esf_passes>1
  fprintf(fid,['<p>固定参考半径，每轮从同一灰度图重新采样。最多 %d 轮，圆心修正量 ≤ %.4g px 时收敛。' ...
   '共 %d 个图案帧，首轮成功后淘汰 %d 个，其中达到上限未收敛 %d 个。明细见单场 Tables/SeedSummary.csv。</p>'], ...
   d.config.esf_passes,d.config.esf_tol_px,S.frame_total,S.rejected_after_first,S.nonconverged);
 end
 if isfield(d.config,'esf_seed_mode')&&strcmp(d.config.esf_seed_mode,'frame_outer')
  fprintf(fid,['<p>零位参考圆由 IsoData %+.0f DN 多帧投票确定。逐帧粗定位失败时，依次使用同一图案在该层的有效外圆圆心中位数和零位圆心。' ...
   '所有帧均使用灰度 ESF 拟合，粗定位圆心仅用于确定采样位置。</p>'],d.config.reference_offset_dn);
 end
else
 fprintf(fid,'</table><p>各方法独立筛选，结果同时受定位和有效覆盖影响。以下对照按方法分别取与 ESF 共同的帧和层，保留双方通过的同一批 ESF 代表点及共同配对。</p>');
end
for j=1:height(d.Comparison), fprintf(fid,'<p>%s</p>',escapehtml(control(d.Comparison(j,:)))); end
for j=1:numel(d.notes), fprintf(fid,'<p>%s</p>',escapehtml(d.notes(j))); end
fprintf(fid,'<h2>场间焦移对照</h2><p>以 F%d 的 Z = 0 为锚点，沿相邻视场累加同名图案的最锐位置差。在指定参考面求二次轨迹导数，重算偏置与 T。该对照不改变全窗直线结果。</p>',R.reference_fov(1));
for j=1:height(R)
 a=R(j,:);
 if a.valid
  fprintf(fid,'<p>%s　T = %.5f mrad</p>',char(a.method),a.T_mrad);
 else
  fprintf(fid,'<p>%s　%s</p>',char(a.method),escapehtml(a.reason));
 end
end
fprintf(fid,'<h2>记录</h2><p>报告工具箱 V%s　评定算法 V%s　随机种子 %d　模拟重放最大误差 %.3g mrad</p><p>%s</p></section></body></html>', ...
 d.toolbox_version,d.version,S.seed,S.replay_max_error_mrad,char(S.result));
end

function str=control(a)
lab='外圆法'; if a.control=="half", lab='独立半高'; end
if a.valid
 str=sprintf('%s与 ESF　%d 点、%d 对　T 分别为 %.4f、%.4f mrad，ESF 减对照 %+.4f mrad',lab,a.points,a.links,a.T_other,a.T_esf,a.delta_T);
else
 str=sprintf('%s与 ESF　%d 点、%d 对　对照侧 %s，ESF 侧 %s',lab,a.points,a.links,char(a.reason_other),char(a.reason_esf));
end
end
function embed(fid,folder,name)
h=fopen(fullfile(folder,name),'rb'); assert(h>=0); g=onCleanup(@()fclose(h));
data=fread(h,Inf,'*uint8');
fprintf(fid,'<img alt="%s" src="data:image/png;base64,%s">',name,matlab.net.base64encode(data(:)'));
end
function t=escapehtml(x)
t=strrep(strrep(strrep(char(x),'&','&amp;'),'<','&lt;'),'>','&gt;');
end
function f=page()
f=figure('Color','w','Visible','off','Position',[20 20 1320 840]);
measurement_plot_style(f);
end
function put(ax,x,y,msg,sz)
text(ax,x,y,char(msg),'Interpreter','none','FontSize',sz,'Color',[.05 .20 .30]);
end
