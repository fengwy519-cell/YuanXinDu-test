function sync=review_quality_tabs(tabs,q,onSample,onObservation,onOmit)
% UI-only panels. The parent owns the selected observation and TIFF indices.
decision=uitab(tabs,'Title','取舍依据','Tag','decision','BackgroundColor','w');
trajectory=uitab(tabs,'Title','圆心轨迹','Tag','trajectory','BackgroundColor','w');
frames=uitab(tabs,'Title','逐帧定位','Tag','frames','BackgroundColor','w');
uncertainty=uitab(tabs,'Title','测量不确定度','Tag','uncertainty','BackgroundColor','w');
[trajBody,trajMode]=viewChoice(trajectory,{'轨迹与残差','各 Z 筛选依据'},'trajectoryMode');
[uncBody,uncMode]=viewChoice(uncertainty,{'全场与单点结果','计算过程与输入'},'uncertaintyMode');
overview=button(.01,.14,'全部 Z 散点',@(~,~)switchMode(false),'allZ');
one=button(.16,.14,'当前 Z 详情',@(~,~)switchMode(true),'oneZ');
mode=uicontrol(frames,'Style','popupmenu','String',{'原始圆心','筛选坐标（扣公共运动）'}, ...
 'Units','normalized','Position',[.32 .92 .245 .06],'Tag','motionMode', ...
 'Value',2,'TooltipString','各自减去同 Z 中位数。无公共位移估计时按原判据使用零补偿。切换仅改变散点和偏移曲线。', ...
 'Callback',@redraw,'BackgroundColor','w','FontSize',9);
prev=button(.59,.095,'上一页',@(~,~)turn(-1),'prevPage');
next=button(.69,.095,'下一页',@(~,~)turn(1),'nextPage');
prevIssue=button(.59,.18,'上一异常帧',@(~,~)findIssue(-1),'prevIssue');
nextIssue=button(.78,.18,'下一异常帧',@(~,~)findIssue(1),'nextIssue');
set([prevIssue nextIssue],'Visible','off','TooltipString','在当前图案中查找识别失败、局部超限或共同跳动的帧');
counter=uicontrol(frames,'Style','text','Units','normalized','Position',[.79 .915 .20 .055], ...
 'BackgroundColor','w','FontSize',9);
body=uipanel(frames,'BorderType','none','BackgroundColor','w','Units','normalized','Position',[0 0 1 .906]);
result=[]; dirty=false; row=[];
key=[]; zi=[]; frame=[]; d=[]; detail=false; mark=[]; rendered=[];
set(tabs,'SelectionChangedFcn',@redraw);
sync=@update;

 function [panel,ctrl]=viewChoice(tab,options,tag)
  ctrl=uicontrol(tab,'Style','popupmenu','Units','normalized','Position',[.02 .918 .29 .065], ...
   'String',options,'BackgroundColor','w','Tag',tag,'Callback',@redraw,'FontSize',10);
  panel=uipanel(tab,'BorderType','none','BackgroundColor','w','Units','normalized','Position',[0 0 1 .91]);
 end
 function h=button(x,w,str,cb,tag)
  h=uicontrol(frames,'Style','pushbutton','String',str,'Units','normalized', ...
   'Position',[x .92 w .065],'Callback',cb,'Tag',tag,'FontSize',9,'Interruptible','off');
 end
 function update(fov,id,scanIndex,k,r,pending)
  if nargin>4
   result=r; dirty=pending; rendered=[]; mark=[];
   T=r.overlap_observations;
   row=find(T.fov==fov&T.id==id,1);
  end
  changed=~isequal(key,[fov id]);
  if changed, key=[fov id]; d=[]; rendered=[]; mark=[]; end
  zi=scanIndex; frame=k;
  if tabs.SelectedTab==frames && ~isempty(mark) && isequal(rendered,zi)
   mark(frame);
  elseif ~isequal(rendered,zi) || changed
   redraw();
  end
 end
 function switchMode(value)
  detail=value; redraw();
 end
 function turn(direction)
  i=find(d.Z.scan_index==zi,1);
  i=max(1,min(d.nz,12*(floor((i-1)/12)+direction)+1));
  onSample(d.Z.scan_index(i),frame);
 end
 function findIssue(direction)
  events=find(~d.F.recognized|d.F.stat_flag|d.F.common_frame);
  if isempty(events), return; end
  current=(find(d.Z.scan_index==zi,1)-1)*d.nf+frame;
  if direction>0
   k=find(events>current,1); if isempty(k), k=1; end
  else
   k=find(events<current,1,'last'); if isempty(k), k=numel(events); end
  end
  ix=events(k);
  inspect(ceil(ix/d.nf),d.F.frame(ix));
 end
 function inspect(i,k)
  if nargin<2||isempty(k), k=frame; end
  detail=true; mark=[]; rendered=[];
  tabs.SelectedTab=frames;
  onSample(d.Z.scan_index(i),k);
 end
 function changeFrame(k)
  onSample(zi,k);
 end
 function redraw(varargin)
  if isempty(key), return; end
  page=tabs.SelectedTab;
  if page==trajectory
   target=trajBody;
  elseif page==frames
   target=body;
  elseif page==decision
   target=decision;
  elseif page==uncertainty
   target=uncBody;
  else
   return
  end
  mark=[]; rendered=[]; delete(get(target,'Children'));
  try
   if page==decision
    plot_review_selection(target,result,q,row,dirty,onObservation);
    rendered=zi; return
   elseif page==uncertainty&&dirty
    review_label(target,[.08 .45 .85 .17],'选点或偏置配对已改变。请先点击“试算远心度与 U”，通过核验后显示新结果。','pendingTrial');
    rendered=zi; return
   end
   if isempty(d), d=pattern_quality_data(q,key(1),key(2)); end
   i=find(d.Z.scan_index==zi,1);
   if page==uncertainty
    plot_review_uncertainty(target,result,d,get(uncMode,'Value')==2,@inspect,onOmit);
   elseif page==trajectory
    if get(trajMode,'Value')==2
     plot_z_review(target,d,@inspect,i);
    else
     plot_pattern_trajectory(target,d,@inspect,i);
    end
   else
    total=ceil(d.nz/12); p=ceil(i/12);
    set([prev next counter prevIssue nextIssue],'Visible','off');
    if detail
     anyIssue=any(~d.F.recognized|d.F.stat_flag|d.F.common_frame);
     set([prevIssue nextIssue],'Visible','on','Enable',enabled(anyIssue));
    end
    if ~detail&&total>1
     set([prev next counter],'Visible','on');
     set(counter,'String',sprintf('第 %d / %d 页',p,total));
     set(prev,'Enable',enabled(p>1)); set(next,'Enable',enabled(p<total));
    end
    set(one,'Enable',enabled(~detail)); set(overview,'Enable',enabled(detail));
    mark=plot_frame_quality(target,d,i,get(mode,'Value')==2,detail,@inspect,@changeFrame);
    mark(frame);
   end
   rendered=zi;
  catch err
   mark=[]; rendered=[];
   delete(get(target,'Children'));
   uicontrol(target,'Style','text','Units','normalized','Position',[.06 .28 .88 .42], ...
    'String',sprintf('无法显示复核记录，请检查 fusion.mat 和对应的 results.mat。\n%s',err.message), ...
    'Tag','qualityError','BackgroundColor','w','ForegroundColor',[.7 .16 .1]);
  end
 end
end
function value=enabled(flag)
value='off'; if flag, value='on'; end
end
