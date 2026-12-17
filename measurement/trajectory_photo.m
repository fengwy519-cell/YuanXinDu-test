function figs=trajectory_photo(d)
% Read V0.9.6.1 audit.mat directly. No TIFF, results.mat or Studies needed.
figs=gobjects(0);
if nargin<1 || isempty(d)
 [file,path]=uigetfile('audit.mat','选择 06_TrajectoryAudit 的 audit.mat');
 if isequal(file,0), return; end
 d=fullfile(path,file);
end
if ischar(d)||isstring(d)
 b=load(d,'d'); d=b.d;
end
P=d.Points; D=d.Neighbors; O=d.Overlap; H=d.Thresholds;
keys=[P.fov P.id]; types=string(P.type);
[a,b]=indices(D,keys);
same=types(a)==types(b); near=(D.near_a|D.near_b)&isfinite(D.delta_rms_px);
fields=unique(P.fov); nPages=ceil(numel(fields)/7);
focus=find(P.worst);
if isempty(focus)
 k=find(P.analyzed); [~,ix]=sort(P.linear_rms_px(k),'descend');
 focus=k(ix(1:min(2,numel(ix))));
 tag='线性残差较大点';
else
 tag='原最大差点对';
end
for page=1:nPages
 f=figure('Name','圆心轨迹拍照摘要','NumberTitle','off','Color','w', ...
  'MenuBar','none','ToolBar','none','Units','normalized','Position',[.035 .07 .93 .84]);
 figs(end+1)=f; measurement_plot_style(f);
 ax=axes('Parent',f,'Position',[0 0 1 1],'Visible','off','XLim',[0 1],'YLim',[0 1]);
 hold(ax,'on');
 put(.025,.957,sprintf('圆心轨迹   |   Y 向弯曲与同帧差分       %d / %d',page,nPages),.039,true);
 put(.025,.895,'各场二次项中位数  (px/mm²)     括号内为图案观测数',.026,true);
 cols=[.03 .115 .308]; lineCells(.844,cols,{'视场','A1','A2'},true);
 rows=fields((page-1)*7+1:min(page*7,numel(fields)));
 for j=1:numel(rows)
  k=P.analyzed&P.fov==rows(j);
  lineCells(.844-.046*j,cols,{sprintf('F%d',rows(j)),group(k&types=="A1"),group(k&types=="A2")},false);
 end
 put(.515,.895,'全场配对中位数   |   场内近邻按对去重',.026,true);
 right=[.515 .666 .729 .821 .911];
 lineCells(.844,right,{'配对','对数','距 mm','差 RMS','|Δcy|'},true);
 pairs(.79,'同类近邻',D,near&same);
 pairs(.735,'异类近邻',D,near&~same);
 pairs(.68,'跨场同名',O,isfinite(O.delta_rms_px));
 put(.515,.612,'差 RMS 为二维差分残差 (px)，|Δcy| 为 Y 向',.023,false);
 put(.515,.571,'二次项差的绝对值 (px/mm²)。两侧用相同 Z。',.023,false);
 put(.515,.53,['跨场来源   ' char(d.match_source)],.023,false);
 plot(ax,[.025 .975],[.479 .479],'-','Color',[.76 .82 .88]);
 put(.025,.436,[tag '   |   同帧近邻的 Y 向二次项及阈值对照'],.028,true);
 low=[.026 .163 .275 .389 .546 .687 .852];
 lineCells(.38,low,{'图案','近邻','共同层','本点 cy','近邻 cy','差 RMS','距 mm'},true);
 for j=1:numel(focus)
  i=focus(j);
  k=find(near&((a==i&D.near_a)|(b==i&D.near_b)));
  [~,ix]=sort(D.distance_mm(k)); k=k(ix);
  y=.334-(j-1)*.154;
  label=sprintf('F%d/%d %s',P.fov(i),P.id(i),char(types(i)));
  if isempty(k), put(.026,y,[label '   无可比近邻'],.023,false); end
  for h=1:numel(k)
   t=k(h); v=[a(t) b(t)]; c=[D.cy_a(t) D.cy_b(t)];
   if v(2)==i, v=fliplr(v); c=fliplr(c); end
   other=sprintf('%d %s',P.id(v(2)),char(types(v(2))));
   lineCells(y-.044*(h-1),low,{label,other,num2str(D.n_z(t)), ...
    sprintf('%+.4f',c(1)),sprintf('%+.4f',c(2)),sprintf('%.3f',D.delta_rms_px(t)), ...
    sprintf('%.2f',D.distance_mm(t))},false);
  end
 end
 txt='同算法改变 DN 的最大单点倾角差 (mrad)   ';
 for i=focus(:)'
  s='无对照';
  if ~isempty(H)
   h=H(H.fov==P.fov(i)&H.id==P.id(i)&H.same_method&isfinite(H.delta_theta_mrad)&H.lost_frames==0,:);
   if ~isempty(h)
    [val,k]=max(h.delta_theta_mrad);
    s=sprintf('%.3f (%g → %g)',val,h.base_dn(k),h.dn(k));
   end
  end
  txt=[txt sprintf('   F%d/%d  %s',P.fov(i),P.id(i),s)];
 end
 put(.025,.035,txt,.022,true);
end

 function s=group(k)
  s='—';
  if any(k), s=sprintf('%+.4f  (%d)',median(P.cy_px_mm2(k)),nnz(k)); end
 end
 function pairs(y,label,T,k)
  row={label,num2str(nnz(k)),'—','—','—'};
  if any(k)
   row(3:5)={sprintf('%.2f',median(T.distance_mm(k))),sprintf('%.3f',median(T.delta_rms_px(k))), ...
    sprintf('%.4f',median(abs(T.cy_a(k)-T.cy_b(k))))};
  end
  lineCells(y,right,row,false);
 end
 function lineCells(y,x,items,bold)
  for col=1:numel(items), put(x(col),y,items{col},.024,bold); end
 end
 function put(x,y,s,sz,bold)
  weight='normal'; color=[.08 .13 .18];
  if bold, weight='bold'; color=[.01 .29 .48]; end
  text(ax,x,y,s,'Units','normalized','FontUnits','normalized','FontSize',sz, ...
   'Interpreter','none','FontWeight',weight,'Color',color,'VerticalAlignment','middle');
 end
end

function [a,b]=indices(t,keys)
[ka,a]=ismember([t.fov_a t.id_a],keys,'rows');
[kb,b]=ismember([t.fov_b t.id_b],keys,'rows');
assert(all(ka&kb),'配对记录与图案表不一致');
end
