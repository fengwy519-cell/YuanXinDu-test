function fig=review_field_patterns(file,resultfile,rawdir)
% Inspect and re-evaluate an accepted fusion without modifying its inputs.
fig=[];
if nargin<1||isempty(file)
 [name,folder]=uigetfile('fusion.mat','选择确认结果或已保存的复核结果');
 if isequal(name,0), return; end
 file=fullfile(folder,name);
end
data=load(file,'r'); base=data.r;
assert(base.summary.ready&&isfield(base,'overlap_observations'),'请打开通过核验的确认版 fusion.mat');
if nargin<3, rawdir=''; end
if nargin<2||isempty(resultfile)
 [~,tag]=fileparts(strrep(base.source_dir,'\','/'));
 local=fullfile(fileparts(fileparts(fileparts(file))),'02_SingleFOV',tag,'results.mat');
 resultfile=fullfile(base.source_dir,'results.mat');
 if isfile(local), resultfile=local; end
 if ~isfile(resultfile)
  [name,folder]=uigetfile('results.mat','定位对应的 02_SingleFOV 单视场结果');
  if isequal(name,0), return; end
  resultfile=fullfile(folder,name);
 end
end
data=load(resultfile,'results'); q=data.results; q.output=fileparts(resultfile);
if isempty(q.output), q.output=pwd; end
initial=pattern_review_plan(base,q); plan=initial; current=base;
T=base.overlap_observations; c=q.config;
[~,zero]=min(abs(c.z_mm)); index=find(T.obs==base.report.worst.obs(1),1);
names=compose("F%d-P%d",T.fov,T.id);
root=measurement_project_root(q.output); paths=review_image_paths(q,root,rawdir);
lastFile=''; info=[]; dirty=false; busy=false;
fig=figure('Name','全视场图案复核','NumberTitle','off','MenuBar','none','ToolBar','none', ...
 'Units','normalized','Position',[.02 .055 .96 .88],'Visible','off','CloseRequestFcn',@closeReview);
pal=measurement_plot_style(fig); set(fig,'DefaultUicontrolFontSize',10);
ink=[.05 .22 .37]; blue=[.02 .36 .57];
header=label([.025 .925 .95 .055],''); set(header,'FontSize',12,'FontWeight','bold','ForegroundColor',ink);
tabs=uitabgroup(fig,'Units','normalized','Position',[.012 .111 .605 .814],'Tag','reviewTabs');
home=uitab(tabs,'Title','全视场复核','Tag','field','BackgroundColor','w');
map=axes('Parent',home,'Units','normalized','Position',[.088 .61 .865 .302]);
uicontrol(home,'Style','text','Units','normalized','Position',[.005 .455 .99 .065], ...
 'String','实心 采用    空心 重合去重    红叉 单场未通过    灰三角 范围外    橙框 人工排除    红框 最大差点对    青圈 当前', ...
 'BackgroundColor','w','FontSize',9);
localAx=axes('Parent',home,'Position',[.086 .109 .49 .27]);
list=uicontrol(home,'Style','listbox','Units','normalized','Position',[.627 .105 .365 .307], ...
 'String',cellstr(names),'Callback',@selectList,'BackgroundColor','w','Interruptible','off');
set(list,'Tag','observations','Value',index,'FontSize',9);
issues=find(~T.ok);
if ismember('review_z',q.patterns.Properties.VariableNames)
 [~,qrow]=ismember([T.fov T.id],[q.patterns.fov q.patterns.id],'rows');
 issues=find(~T.ok | q.patterns.review_z(qrow));
end
for direction=[-1 1]
 if direction<0, titleText='上一待查点'; else, titleText='下一待查点'; end
 uicontrol(home,'Style','pushbutton','Units','normalized','Position',[.627+.094*(1+direction) .023 .174 .065], ...
  'String',titleText,'Callback',@(~,~)visitIssue(direction),'Enable',onoff(~isempty(issues)), ...
  'TooltipString','循环查看单场未通过或有超限 Z 保留的观测','FontSize',9);
end
btn([.025 .035 .132 .06],'最大差点 A',@(~,~)worst(1));
btn([.166 .035 .132 .06],'最大差点 B',@(~,~)worst(2));
other=btn([.307 .035 .145 .06],'切换重合观测',@nextPeer);
btn([.461 .035 .146 .06],'恢复原始选点',@reset);
detail=label([.631 .803 .362 .119],''); set(detail,'FontSize',9,'ForegroundColor',ink,'Tag','patternSummary');
raw=axes('Parent',fig,'Position',[.634 .55 .164 .216]);
mask=axes('Parent',fig,'Position',[.815 .55 .164 .216]);
zpick=ui('popupmenu',[.635 .477 .147 .05],cellstr(compose("Z  %+.3g mm",c.z_mm(:))),@sampleChanged);
set(zpick,'Value',zero,'Tag','z');
frame=ui('popupmenu',[.792 .477 .083 .05],cellstr(compose("帧 %d",(1:c.nframe)')),@sampleChanged);
set(frame,'Value',ceil(c.nframe/2),'Tag','frame');
btn([.884 .48 .094 .05],'定位原图',@locate);
overlay=ui('checkbox',[.635 .428 .34 .042],'叠加外圆拟合轮廓与圆心',@preview);
set(overlay,'Value',1);
msg=label([.635 .359 .345 .067],'');
take=ui('checkbox',[.635 .319 .35 .049],'采用该观测作为最终测量点（同位置单选）',@editPlan);
set(take,'Tag','include');
block=ui('checkbox',[.635 .266 .35 .049],'将该观测移出场间偏置估计（单独控制）',@editPlan);
set(block,'Tag','blockBias');
state=label([.635 .112 .35 .139],''); set(state,'ForegroundColor',ink);
test=btn([.635 .035 .155 .06],'试算远心度与 U',@simulate);
saveBtn=btn([.801 .035 .177 .06],'确认并另存结果',@publish);
set(saveBtn,'BackgroundColor',blue,'ForegroundColor','w','Enable','off','Tag','save');
set(test,'Tag','trial');
syncQuality=review_quality_tabs(tabs,q,@pickSample,@selectObservation,@omitPoint);
review_label(findobj(tabs,'Tag','trajectory'),[.334 .919 .66 .062], ...
 '切换查看预测误差与阈值。点击图中 Z 位置查看逐帧数据。','trajectoryHint');
review_label(findobj(tabs,'Tag','uncertainty'),[.334 .919 .66 .062], ...
 '切换查看计算式、各 Z 的样本数、拟合权重与残差。','uncertaintyHint');
tabs.SelectedTab=home;
set(fig,'Visible','on'); refreshView();

 function pickSample(scanIndex,k)
  set(zpick,'Value',scanIndex); set(frame,'Value',k);
  sampleChanged();
 end
 function sampleChanged(varargin)
  syncQuality(T.fov(index),T.id(index),get(zpick,'Value'),get(frame,'Value'));
  preview();
 end

 function h=ui(style,pos,str,cb)
  h=uicontrol(fig,'Style',style,'Units','normalized','Position',pos,'String',str, ...
   'Callback',cb,'Interruptible','off','BusyAction','cancel');
  if ismember(string(style),["text","checkbox","listbox","popupmenu"])
   set(h,'BackgroundColor','w','HorizontalAlignment','left');
  end
 end
 function h=label(pos,str)
  h=ui('text',pos,str,[]);
 end
 function h=btn(pos,str,cb)
  h=ui('pushbutton',pos,str,cb);
 end
 function s=onoff(flag)
  s='off'; if flag, s='on'; end
 end
 function closeReview(~,~)
  if busy, return; end
  if ~isequaln(plan,initial)&&~strcmp(questdlg('放弃当前未保存的复核选择？','关闭复核','放弃','返回','返回'),'放弃'), return; end
  delete(fig);
 end
 function selectList(~,~)
  index=get(list,'Value'); refreshView();
 end
 function selectObservation(i)
  index=i; refreshView();
 end
 function visitIssue(direction)
  if direction>0
   i=find(issues>index,1); if isempty(i), i=1; end
  else
   i=find(issues<index,1,'last'); if isempty(i), i=numel(issues); end
  end
  selectObservation(issues(i));
 end
 function change=omitPoint(obs)
  assert(~busy&&~dirty,'请先完成当前试算');
  busy=true; guard=onCleanup(@unlock);
  change=review_omit_point(q,current,obs);
 end
 function worst(i)
  index=find(T.obs==current.report.worst.obs(i),1); refreshView();
 end
 function nextPeer(~,~)
  peers=find(T.group==T.group(index));
  index=peers(1+mod(find(peers==index),numel(peers))); refreshView();
 end
 function click(ax,~)
  pt=get(ax,'CurrentPoint'); d=hypot(T.x-pt(1,1),T.y-pt(1,2));
  if ax==localAx, d(T.fov~=T.fov(index))=Inf; end
  [~,index]=min(d);
  if ax==map
   chosen=find(T.group==T.group(index)&plan.include,1);
   if ~isempty(chosen), index=chosen; end
  end
  refreshView();
 end
 function reset(~,~)
  plan=initial; current=base; dirty=false; refreshView();
 end
 function refreshView()
  t=T(index,:); A=field_selection_table(current); W=current.report.worst;
  B=base.report.summary; S=current.report.summary;
  baseline=sprintf('%.4f ± %.4f mrad',B.relative_xy_mrad,B.U_cond_k2_mrad);
  if dirty
   heading=sprintf('复核前  %s    |    已选 %d 点，待试算',baseline,nnz(plan.include));
  elseif isequaln(plan,initial)
   heading=sprintf('全视场相对远心度  %s    |    %d 个测量点',baseline,B.dedup_count);
  else
   heading=sprintf('复核前  %s    |    复核后（试算）  %.4f ± %.4f mrad    |    %d 个测量点', ...
    baseline,S.relative_xy_mrad,S.U_cond_k2_mrad,S.dedup_count);
  end
  set(header,'String',[heading '    ·    条件扩展不确定度 (k=2)']);
  cla(map,'reset'); colors=draw_field_map(map,T,A,current.pairs,current.report.points,W,pal);
  plot(map,t.x,t.y,'o','MarkerSize',18,'Color',[0 .65 .72],'LineWidth',2);
  caption='全视场主光线相对倾角与配对编号';
  if dirty, caption='全视场倾角与点对（尚未应用新选择）'; end
  title(map,caption);
  cla(localAx,'reset'); hold(localAx,'on'); grid(localAx,'on');
  rows=find(T.fov==t.fov); tags=A.status;
  if dirty
   tags(plan.eligible&~plan.include)="人工排除";
   tags(plan.eligible&~plan.include&ismember(T.group,T.group(plan.include)))="重合去重";
   tags(plan.include)="采用";
  end
  labels=tags;
  labels(plan.block_bias)=labels(plan.block_bias)+" · 退出偏置";
  if dirty, labels="待算 "+labels; end
  for ii=rows'
   col=colors(ii,:); fill='none'; marker='o';
   if plan.include(ii), fill=col; end
   if tags(ii)=="单场未通过", marker='x'; col=[.78 .12 .13]; end
   if tags(ii)=="范围外", marker='^'; col=[.4 .4 .4]; end
   if tags(ii)=="人工排除", marker='s'; col=[.95 .42 0]; end
   plot(localAx,T.x(ii),T.y(ii),marker,'MarkerSize',8,'Color',col,'MarkerFaceColor',fill);
   if A.max_pair(ii), plot(localAx,T.x(ii),T.y(ii),'rs','MarkerSize',13); end
   text(localAx,T.x(ii),T.y(ii),sprintf('  %d',T.id(ii)),'FontSize',9);
  end
  plot(localAx,t.x,t.y,'o','MarkerSize',18,'Color',[0 .65 .72],'LineWidth',2);
  dx=max(1,max(T.x(rows))-min(T.x(rows))); dy=max(1,max(T.y(rows))-min(T.y(rows)));
  xlim(localAx,[min(T.x(rows))-.1*dx max(T.x(rows))+.18*dx]);
  ylim(localAx,[min(T.y(rows))-.12*dy max(T.y(rows))+.12*dy]);
  title(localAx,sprintf('F%d  图案编号与当前选择',t.fov)); xlabel(localAx,'X (mm)'); ylabel(localAx,'Y (mm)');
  for ax=[map localAx]
   set(get(ax,'Children'),'HitTest','off','PickableParts','none');
   set(ax,'ButtonDownFcn',@click,'FontSize',9,'HitTest','on','PickableParts','all');
  end
  set(list,'String',cellstr(names+"   "+labels),'Value',index);
  set(other,'Enable',onoff(nnz(T.group==t.group)>1));
  set(take,'Value',plan.include(index),'Enable',onoff(plan.eligible(index)));
  set(block,'Value',plan.block_bias(index),'Enable',onoff(plan.linked(index)));
  pair=A.pair_ids(index); if strlength(pair)==0, pair="无"; end
  flags={'否','是'};
  p=q.patterns(q.patterns.fov==t.fov&q.patterns.id==t.id,:);
  [~,qc]=review_pattern_gates(p,q.refine_config);
  if ~t.ok, qc=['未通过 · ' qc]; end
  set(detail,'String',sprintf(['%s    X %+.3f   Y %+.3f mm    配对 %s\n' ...
   '边界余量 %.3f mm    拟合 Z %d/%d    %s\n圆心轨迹线性拟合 RMS (U, V) = (%.3f, %.3f) px\n' ...
   '计算记录  %s    参与偏置  %s    详见“取舍依据”'],char(names(index)),t.x,t.y,char(pair),...
   t.clearance_mm,t.nz,numel(c.z_mm),qc,p.rms_u,p.rms_v,char(A.status(index)),flags{1+A.bias_used(index)}));
  set(saveBtn,'Enable',onoff(~dirty&&~isequaln(plan,initial)));
  set(test,'Enable',onoff(dirty));
  hint='“取舍依据”可查阈值与重合观测。选点和偏置参与分别控制。';
  if dirty, hint='选点已更改，点击试算后更新全场图和最大差点对。'; end
  set(state,'String',sprintf('当前选择 %d 点    最大差点对 F%d-P%d / F%d-P%d\n%s\n%s', ...
   nnz(plan.include),W.fov(1),W.id(1),W.fov(2),W.id(2),hint,char(plan.note(index))));
  syncQuality(t.fov,t.id,get(zpick,'Value'),get(frame,'Value'),current,dirty);
  preview();
 end

 function locate(~,~)
  folder=uigetdir(pwd,'选择包含 X_坐标.tif 的原始图像目录');
  if isequal(folder,0), return; end
  paths=review_image_paths(q,root,folder); lastFile=''; preview();
 end
 function preview(varargin)
  set(msg,'TooltipString','');
  cla(raw,'reset'); cla(mask,'reset'); axis(raw,'off'); axis(mask,'off');
  try
   t=T(index,:); path=paths{t.fov};
   assert(~isempty(path)&&isfile(path),'请点击“定位原图”，选择含 X_%g.tif 的目录。',c.x_mm(t.fov));
   set(msg,'TooltipString',path);
   if ~strcmp(lastFile,path), info=imfinfo(path); lastFile=path; end
   v=review_pattern_frame(q,t,get(zpick,'Value'),get(frame,'Value'),path,info);
   imagesc(raw,v.x,v.y,v.raw);
   if v.direct
    imagesc(mask,v.x,v.y,v.gray);
    switch v.seed_source
     case "frame", caption='ESF · 本帧外圆初值';
     case "layer_median", caption='ESF · 同层中位数初值';
     case "reference", caption='ESF · 回退至零位';
     otherwise, caption='ESF · 固定零位初值';
    end
   else
    imagesc(mask,v.x,v.y,~v.mask,[0 1]); caption=sprintf('二值图 · %.1f DN',v.threshold);
   end
   for ax=[raw mask]
    colormap(ax,gray(256)); axis(ax,'image'); axis(ax,'off'); hold(ax,'on');
    if v.ok&&get(overlay,'Value')
     phi=linspace(0,2*pi,160);
     plot(ax,v.uv(1)+v.radius*cos(phi),v.uv(2)+v.radius*sin(phi),'Color',[0 .85 .5]);
     plot(ax,v.uv(1),v.uv(2),'+','Color',[1 .35 .1],'MarkerSize',10);
    end
   end
   title(raw,sprintf('原图 · 第 %d 页',v.page)); title(mask,caption);
   set(msg,'ForegroundColor',ink,'String',frameDescription(v,c));
  catch err
   set(msg,'String',err.message,'ForegroundColor',[.76 .19 .08]);
  end
 end
 function editPlan(src,~)
  next=plan; val=logical(get(src,'Value'));
  if src==take
   if val, next.include(T.group==T.group(index))=false; end
   next.include(index)=val;
  else
   next.block_bias(index)=val;
  end
  changed=next.include~=plan.include|next.block_bias~=plan.block_bias;
  if nnz(next.include)<2
   warndlg('至少保留两个物理点'); refreshView(); return
  end
  why=inputdlg({sprintf('%s  记录复核依据（轮廓、裁切或定位异常等）',char(names(index)))}, ...
   '图案复核记录',[1 60]);
  if isempty(why)||isempty(strtrim(why{1})), refreshView(); return; end
  next.note(changed)=string(strtrim(why{1}));
  next.review_z(changed)=c.z_mm(get(zpick,'Value'));
  next.review_frame(changed)=get(frame,'Value');
  plan=next; dirty=true; refreshView();
 end
 function cfg=reviewConfig()
  cfg=base.config; cfg.pattern_review=plan;
  cfg.review_baseline=base.report.summary;
  cfg.review_baseline.source_fusion=string(file);
 end
 function simulate(~,~)
  if busy, return; end
  busy=true; guard=onCleanup(@unlock);
  set(state,'String','正在重新计算场间偏置、最大角度差和条件扩展不确定度…'); drawnow nocallbacks
  try
   candidate=run_field_fusion(q,reviewConfig(),true);
   if ~candidate.summary.ready
    E=candidate.edges; failed=compose("F%d/F%d",E.fov_a(~E.usable),E.fov_b(~E.usable));
    set(state,'String',['试算未通过，请检查剩余配对数及一致性  ' char(strjoin(failed,"、"))]); return
   end
   current=candidate; dirty=false; refreshView();
  catch err
   set(state,'String',err.message); errordlg(err.message,'试算失败');
  end
 end
 function unlock()
  busy=false;
 end
 function publish(~,~)
  if dirty||busy||isequaln(plan,initial), return; end
  if ~strcmp(questdlg(sprintf('保留 %d 个测量点，另存至新的 Review 目录？原结果保持不变。',nnz(plan.include)), ...
   '确认复核结果','另存','返回','返回'),'另存'), return; end
  busy=true; guard=onCleanup(@unlock);
  set(state,'String','正在生成复核报告…'); drawnow nocallbacks
  try
   cfg=reviewConfig(); cfg.plots=true;
   saved=run_field_fusion(q,cfg);
   assert(saved.summary.ready&&~isempty(saved.final_output),'复核未通过，未生成报告');
   disp(saved.final_output);
   if ispc, try, winopen(saved.final_output); catch, warning('请手动打开结果目录'); end; end
   msgbox(saved.final_output,'已另存复核结果'); delete(fig);
  catch err
   set(state,'String',err.message); errordlg(err.message,'保存失败');
  end
 end
end

function text=frameDescription(v,c)
if ~v.stored_ok
 switch string(v.reason)
  case "not_converged", why='ESF 已达到迭代上限，圆心未收敛';
  case "outside_window", why='ESF 圆心超出初始搜索范围';
  case "esf_failed", why='ESF 有效对径采样不足';
  case "no_component", why='没有找到完整的连通区域';
  case "boundary_component", why='图案接触图像边缘';
  case "component_geometry", why='位置、半径或圆度不符合要求';
  case "ambiguous_component", why='存在多个候选轮廓';
  case "open_contour", why='轮廓未闭合或采样点不足';
  case "circle_geometry", why='圆拟合几何条件不足';
  case "mask_circle_residual"
   why='圆心、半径或圆周残差超限';
   if v.rms>c.mask_circle_rms_px
    why=sprintf('外圆 RMS %.4g > %.4g px',v.rms,c.mask_circle_rms_px);
   end
  case "ok", why='本次定位成功，历史失败原因未保存';
  otherwise, why='未找到有效圆心';
 end
 text=sprintf('原记录未识别，未用于拟合\n当前页复算  %s',why);
else
 state='参与单场拟合';
 if ~v.kept, state='帧未保留，原因见逐帧定位'; elseif ~v.fit, state='帧保留，该 Z 未拟合'; end
 if v.direct
  text=sprintf('ESF %d 轮 · %d 条径线 · RMS %.4g px\n%s · 末轮修正 %.4g px', ...
   v.diagnostics.passes,v.diagnostics.rays,v.rms,state,v.diagnostics.step);
 else
  text=sprintf('%s    中值窗口 %d    外圆 RMS %.4g px\n%s', ...
   char(c.threshold_method),c.denoise_median_size,v.rms,state);
 end
end
end
