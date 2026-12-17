function plot_review_selection(parent,r,q,i,dirty,onObservation)
T=r.overlap_observations; A=field_selection_table(r);
t=T(i,:); group=find(T.group==t.group); peers=T(group,:);
P=q.patterns(q.patterns.fov==t.fov&q.patterns.id==t.id,:);
[checks,~]=review_pattern_gates(P,q.refine_config);
representative=find(T.group==t.group&A.in_result,1);
names=compose("F%d-P%d",T.fov,T.id);
M=r.report.sensitivity;
edges=M(M.obs_a==t.obs|M.obs_b==t.obs,:);
note="";
if isfield(r.config,'pattern_review'), note=r.config.pattern_review.note(i); end
switch A.status(i)
 case "采用"
  why="本位置使用该观测的补偿后倾角。";
 case "重合去重"
  why="同一位置只计一次，最终采用 "+names(representative)+"。本观测通过单场检查。";
 case "范围外"
  why="坐标超出设定的视场范围。";
 case "人工排除"
  why="本物理位置已由人工从最终点集中移除。";
 otherwise
  why="单场检查未通过，见下表。需核对原图与拟合记录。";
end
if ~t.infield && ~t.ok, why=why+" 该位置也超出视场范围。"; end
if strlength(note)>0, why=why+" 复核记录  "+note; end
if dirty, why="待试算，以下为上次计算。"+why; end
head=review_label(parent,[.022 .876 .955 .112],char(names(i)+"  ·  "+A.status(i)+"    "+why),'selectionReason');
set(head,'FontWeight','bold','TooltipString',char(why));
review_label(parent,[.022 .818 .95 .05],'单场质量判据    所有方向均须通过。帧间 SD 取实际参与拟合的各 Z 中的最大值。','criteriaTitle');
review_table(parent,[.022 .487 .95 .33],checks,{'检查项','测量值','判据','单位','结论'}, ...
 [180 98 95 103 102],'patternGates');
if numel(group)>1
 intro='同位置观测对照    默认先选边界余量较大者，余量相同时选轨迹合成 RMS 较小者。点击行切换。';
else
 intro='本位置只有一个观测。可查看轨迹和逐帧记录，核对原图与外圆。';
end
review_label(parent,[.022 .411 .96 .067],intro,'peerRule');
bias=repmat("否",numel(group),1); bias(A.bias_used(group))="是";
vals=[peers.clearance_mm hypot(peers.rms_u,peers.rms_v) peers.tx_corrected peers.ty_corrected];
data=[cellstr(names(group)) cellstr(A.status(group)) cellstr(bias) review_numbers(vals)];
tbl=review_table(parent,[.022 .251 .95 .156],data, ...
 {'观测','最终点','参与偏置','余量 mm','RMS px','补偿 X mrad','补偿 Y mrad'}, ...
 [81 90 72 79 78 101 101],'peerTable');
set(tbl,'CellSelectionCallback',@visit);
if isempty(edges)
 desc="没有重合配对，不参与场间偏置估计。";
else
 desc=strings(height(edges),1);
 for k=1:height(edges)
  e=edges(k,:);
  if e.excluded
   msg="已退出偏置估计，原因  "+e.reason;
  elseif ~all(T.ok(ismember(T.obs,[e.obs_a e.obs_b])))
   msg="至少一侧未通过单场质量检查";
  elseif e.n_common_z<q.refine_config.min_z
   msg=compose("未用于偏置，共同有效 Z 为 %d，要求至少 %d",e.n_common_z,q.refine_config.min_z);
  elseif ~e.usable
   msg="偏置估计输入不完整，见配对记录";
  else
   msg=compose("参与偏置，共同 Z 为 %d 个，补偿后两侧倾角相差 %.4g mrad",e.n_common_z,hypot(e.post_dx,e.post_dy));
  end
  desc(k)=compose("配对 %d   ",e.match_id)+msg;
 end
end
txt=char(strjoin(desc,newline));
h=review_label(parent,[.022 .115 .96 .121],txt,'biasReason'); set(h,'TooltipString',txt);
review_label(parent,[.022 .013 .965 .094], ...
 '代表点决定全场角度范围，偏置配对用于估计场间差异。重合去重后仍可能参与偏置。红框只标最大角度差点对，不能据此判定异常。','selectionHelp');
 function visit(~,event)
  if ~isempty(event.Indices), onObservation(group(event.Indices(1,1))); end
 end
end
