function sync=review_quality_tabs(tabs,q,onSample)
% UI-only panels. The parent owns the selected observation and TIFF indices.
trajectory=uitab(tabs,'Title','圆心轨迹与不确定度','Tag','trajectory','BackgroundColor','w');
frames=uitab(tabs,'Title','逐帧定位','Tag','frames','BackgroundColor','w');
overview=button(.01,.14,'全部 Z 散点',@(~,~)switchMode(false),'allZ');
one=button(.16,.14,'当前 Z 详情',@(~,~)switchMode(true),'oneZ');
mode=uicontrol(frames,'Style','popupmenu','String',{'原始圆心','扣除公共运动'}, ...
 'Units','normalized','Position',[.32 .92 .245 .06],'Tag','motionMode', ...
 'TooltipString','每个 Z 分别减去对应坐标的中位数，仅改变显示。无公共位移的帧在补偿图中留空。', ...
 'Callback',@redraw,'BackgroundColor','w','FontSize',9);
prev=button(.59,.095,'上一页',@(~,~)turn(-1),'prevPage');
next=button(.69,.095,'下一页',@(~,~)turn(1),'nextPage');
counter=uicontrol(frames,'Style','text','Units','normalized','Position',[.79 .915 .20 .055], ...
 'BackgroundColor','w','FontSize',9);
body=uipanel(frames,'BorderType','none','BackgroundColor','w','Units','normalized','Position',[0 0 1 .906]);
key=[]; zi=[]; frame=[]; d=[]; detail=false; mark=[]; rendered=[];
set(tabs,'SelectionChangedFcn',@redraw);
sync=@update;

 function h=button(x,w,str,cb,tag)
  h=uicontrol(frames,'Style','pushbutton','String',str,'Units','normalized', ...
   'Position',[x .92 w .065],'Callback',cb,'Tag',tag,'FontSize',9,'Interruptible','off');
 end
 function update(fov,id,scanIndex,k)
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
  if page~=trajectory&&page~=frames, return; end
  if page==trajectory, target=trajectory; else, target=body; end
  mark=[]; rendered=[]; delete(get(target,'Children'));
  try
   if isempty(d), d=pattern_quality_data(q,key(1),key(2)); end
   i=find(d.Z.scan_index==zi,1);
   if page==trajectory
    plot_pattern_trajectory(target,d,@inspect,i);
   else
    total=ceil(d.nz/12); p=ceil(i/12);
    set([prev next counter],'Visible','off');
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
    'String',sprintf('无法显示图案质量记录，请检查单场 results.mat。\n%s',err.message), ...
    'Tag','qualityError','BackgroundColor','w','ForegroundColor',[.7 .16 .1]);
  end
 end
end
function value=enabled(flag)
value='off'; if flag, value='on'; end
end
