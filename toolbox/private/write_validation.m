function write_validation(a)
% Self-contained comparison. Keep invalid rows visible and never rank by U.
T=a.iterative; L=a.layers;
fid=fopen(a.report,'wt','n','UTF-8'); assert(fid>=0,'无法写入阈值核验报告');
guard=onCleanup(@()fclose(fid));
fprintf(fid,['<!doctype html><html lang="zh"><meta charset="utf-8"><title>ESF 阈值稳定性核验</title>' ...
 '<style>body{font:16px/1.55 sans-serif;color:#203348;margin:3%% auto;width:94%%;max-width:1150px}' ...
 'table{width:100%%;border-collapse:collapse}th,td{text-align:right;padding:5px;border-bottom:1px solid #ccd6df}' ...
 'th{background:#e9f1f7}h2{font-size:19px;color:#12675d}tr.zero{background:#e5f7ee;font-weight:bold}' ...
 '@media print{body{font-size:10pt}tr{break-inside:avoid}}</style><body><h1>ESF 阈值稳定性核验</h1>' ...
 '<p>最多 %d 轮，停止条件 %.4g px。绿色行为自动零偏置。角度及条件扩展不确定度 U（k=2）单位为 mrad。</p>'],a.max_passes,a.tolerance_px);
fprintf(fid,'<h2>独立筛选</h2><table><tr><th>偏置 DN<th>定位成功<th>未收敛<th>合格观测<th>全跨度观测<th>配对<th>代表点<th>T<th>U<th>最大差点对</tr>');
for i=1:3
 b=T(i,:); tag=''; if i==2, tag=' class="zero"'; end
 fprintf(fid,'<tr%s><td>%+d<td>%d<td>%d<td>%d<td>%d<td>%d<td>%d<td>%.6f<td>%.6f<td>%s</tr>', ...
  tag,b.offset_dn,b.located,b.nonconverged,b.qualified,b.full_span,b.links,b.points,b.T_mrad,b.U_k2_mrad,char(b.worst_pair));
end
fprintf(fid,'</table>');
extents(fid,T.T_mrad,T.U_k2_mrad);
fprintf(fid,['<h2>三档迭代结果的共同集合</h2><p>固定零偏置的代表点身份，取三档共同有效的帧、层和配对。' ...
 '变动数统计各档独立筛选与零偏置相比，进入或退出的观测和配对数。</p>' ...
 '<table><tr><th>偏置 DN<th>观测变动<th>配对变动<th>共同点<th>共同配对<th>T<th>U<th>状态</tr>']);
for i=1:3
 b=T(i,:);
 fprintf(fid,'<tr><td>%+d<td>%d<td>%d<td>%d<td>%d<td>%.7f<td>%.7f<td>%s</tr>', ...
 b.offset_dn,b.changed_patterns,b.changed_links,b.common_points,b.common_links,b.common_T,b.common_U_k2,char(b.common_status));
end
fprintf(fid,'</table>');
extents(fid,T.common_T,T.common_U_k2);
fprintf(fid,['<h2>逐层覆盖</h2><p>每格依次为定位成功、其中第 4–10 轮找回、进入轨迹拟合的图案帧数。' ...
 '请重点核对扫描两端。收敛一致性不能证明绝对准确度。</p><table><tr><th>Z (mm)<th>总数<th>−500 DN<th>0 DN<th>+500 DN</tr>']);
for z=unique(L.z_mm)'
 v=sortrows(L(L.z_mm==z,:),'offset_dn');
 fprintf(fid,'<tr><td>%g<td>%d',z,v.frames(1));
 for i=1:3
  fprintf(fid,'<td>%d / %d / %d',v.located(i),v.recovered_after_3(i),v.fit_frames(i));
 end
 fprintf(fid,'</tr>');
end
fprintf(fid,'</table></body></html>');
end

function extents(fid,t,u)
if all(isfinite([t;u]))
 fprintf(fid,'<p>三档极差　T %.6g mrad　U %.6g mrad</p>',max(t)-min(t),max(u)-min(u));
else
 fprintf(fid,'<p>对照不完整，无法计算极差。请查看 iterative.csv 中的状态。</p>');
end
end
