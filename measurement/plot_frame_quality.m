function mark=plot_frame_quality(parent,d,selected,compensate,detail,jumpToZ,pickFrame)
% One scale across all Z groups. No frame is dropped by the viewer.
F=d.F; Z=d.Z; n=d.nf;
if compensate, xy=F.corrected_delta; else, xy=F.raw_delta; end
extent=1.18*max([.01;abs(xy(isfinite(xy)))]);
blue=[0 .34 .63]; amber=[.92 .46 .02]; red=[.8 .14 .14]; green=[0 .54 .35];
neutral=[.46 .5 .54];
msg=label([.005 .94 .99 .055],'');
if ~detail
 first=12*floor((selected-1)/12)+1;
 count=min(12,d.nz-first+1);
 nc=min(4,ceil(sqrt(count*1.3))); nr=ceil(count/nc);
 for h=1:count
  j=first+h-1; col=mod(h-1,nc); row=floor((h-1)/nc);
  pos=[(col+.16)/nc .091+.823*(nr-row-1)/nr .72/nc .595/nr];
  ax=chart(pos,sprintf('cloud%d',j)); rows=groupRows(j);
  scatterGroup(ax,rows,extent,false);
  shade=[.2 .26 .35]; if ~Z.fit_used(j), shade=red; elseif Z.review(j), shade=amber; end
  if j==selected, shade=green; set(ax,'LineWidth',1.7,'XColor',green,'YColor',green); end
  title(ax,sprintf('%+.3g mm   %d/%d',Z.z(j),Z.n(j),n),'Color',shade,'FontSize',9);
  if j==selected, current=ring(ax); end
  connect(ax,@(src,~)cloudClick(src,j));
 end
 label([.005 .005 .99 .062],'蓝点 保留    红叉 局部异常    橙圈 共同跳动    灰点 组内未保留    黑十字 保留帧均值    绿圈 当前帧');
 mark=@selectCloud;
else
 rows=groupRows(selected); G=F(rows,:); v=xy(rows,:);
 lim=1.25*max([.01;abs(v(isfinite(v)))]);
 ax=chart([.07 .506 .331 .352],'frameCloud');
 scatterGroup(ax,rows,lim,true); current=ring(ax);
 title(ax,'圆心散点与帧号','FontSize',10);
 xlabel(ax,'ΔU (px)'); ylabel(ax,'ΔV (px)');
 connect(ax,@(src,~)cloudClick(src,selected));
 coord=chart([.511 .714 .46 .15],'frameUV');
 plot(coord,G.frame,v(:,1),'o-','Color',blue,'MarkerSize',3);
 plot(coord,G.frame,v(:,2),'s-','Color',amber,'MarkerSize',3);
 ylabel(coord,'偏移 (px)'); title(coord,'ΔU（蓝）与 ΔV（橙）随帧号的变化','FontSize',9);
 set(coord,'XLim',[.5 n+.5],'XTickLabel',[]);
 guides=gobjects(1,2); guides(1)=guide(coord); connect(coord,@seriesClick);
 circle=chart([.511 .493 .46 .117],'frameRMS');
 plot(circle,G.frame,G.circle_rms_px,'o-','Color',blue,'MarkerSize',3);
 bad=~G.recognized|G.stat_flag;
 plot(circle,G.frame(bad),G.circle_rms_px(bad),'x','Color',red,'MarkerSize',7);
 xlim(circle,[.5 n+.5]); xlabel(circle,'帧号'); ylabel(circle,'RMS (px)');
 title(circle,'单帧外圆拟合 RMS','FontSize',9);
 guides(2)=guide(circle); connect(circle,@seriesClick);
 data=num2cell([G.frame G.page round(v,4) round(G.circle_rms_px,4)]);
 data(~isfinite([G.frame G.page v G.circle_rms_px]))={'—'};
 data(:,6)=cellstr(G.state);
 data(:,7)=yesno(G.in_fit); data(:,8)=yesno(G.has_motion);
 uitable('Parent',parent,'Units','normalized','Position',[.01 .012 .98 .318], ...
  'Data',data,'RowName',[],'ColumnName',{'帧号','页码','ΔU (px)','ΔV (px)','圆 RMS (px)','帧状态','用于拟合','可补偿'}, ...
  'ColumnWidth',{46 52 72 72 85 133 68 57},'FontSize',9,'Tag','frameTable', ...
  'ColumnEditable',false(1,8),'CellSelectionCallback',@tableClick);
 mark=@selectDetail;
end

 function cells=yesno(m)
  a=repmat("否",size(m)); a(m)="是"; cells=cellstr(a);
 end
 function ix=groupRows(j)
  ix=(j-1)*n+(1:n);
 end
 function obj=label(pos,str)
  obj=uicontrol(parent,'Style','text','Units','normalized','Position',pos, ...
   'String',str,'BackgroundColor','w','FontSize',9,'ForegroundColor',[.08 .25 .38]);
 end
 function a=chart(pos,tag)
  a=axes('Parent',parent,'Units','normalized','Position',pos,'Tag',tag,'FontSize',8);
  hold(a,'on'); grid(a,'on');
 end
 function connect(a,cb)
  set(get(a,'Children'),'HitTest','off','PickableParts','none');
  set(a,'ButtonDownFcn',cb,'PickableParts','all','Interruptible','off','BusyAction','cancel');
 end
 function obj=ring(a)
  obj=plot(a,NaN,NaN,'o','MarkerSize',11,'Color',green,'LineWidth',1.6);
 end
 function obj=guide(a)
  yl=ylim(a); ylim(a,yl);
  obj=line(a,[1 1],yl,'Color',green,'LineStyle',':','LineWidth',1.5);
 end
 function scatterGroup(a,ix,bound,numbered)
  u=xy(ix,1); w=xy(ix,2);
  kept=F.stat_keep(ix); local=F.stat_flag(ix); shared=F.common_frame(ix);
  plot(a,u,w,'.','Color',neutral,'MarkerSize',9);
  plot(a,u(kept),w(kept),'.','Color',blue,'MarkerSize',10);
  plot(a,u(shared),w(shared),'o','Color',amber,'MarkerSize',8);
  plot(a,u(local),w(local),'x','Color',red,'MarkerSize',7,'LineWidth',1.5);
  if any(kept)
   plot(a,mean(u(kept),'omitnan'),mean(w(kept),'omitnan'),'k+','MarkerSize',9,'LineWidth',1.4);
  end
  if numbered
   for i=find(isfinite(u)&isfinite(w))'
    text(a,u(i),w(i),sprintf(' %d',i),'FontSize',8,'VerticalAlignment','bottom');
   end
  end
  if ~any(isfinite(u)), text(a,0,0,'无可绘制坐标','HorizontalAlignment','center','FontSize',8); end
  axis(a,'equal'); xlim(a,[-bound bound]); ylim(a,[-bound bound]);
 end
 function cloudClick(a,j)
  pt=get(a,'CurrentPoint'); ix=groupRows(j);
  dist=hypot(xy(ix,1)-pt(1,1),xy(ix,2)-pt(1,2));
  dist(~isfinite(dist))=Inf;
  [best,k]=min(dist);
  if ~isfinite(best), k=[]; end
  if ~detail, jumpToZ(j,k); elseif ~isempty(k), pickFrame(k); end
 end
 function seriesClick(a,~)
  pt=get(a,'CurrentPoint'); pickFrame(min(n,max(1,round(pt(1,1)))));
 end
 function tableClick(~,event)
  if ~isempty(event.Indices), pickFrame(event.Indices(1,1)); end
 end
 function highlight(k)
  i=(selected-1)*n+k;
  set(current,'XData',xy(i,1),'YData',xy(i,2));
 end
 function selectCloud(k)
  highlight(k);
  suffix=''; if compensate, suffix=sprintf('   无补偿值 %d 帧',nnz(~F.has_motion)); end
  set(msg,'String',sprintf('横轴 ΔU / 纵轴 ΔV (px)    各图统一 ±%.3g px    标题为保留帧数 / 总帧数    点击散点查看该帧%s',extent,suffix));
 end
 function selectDetail(k)
  highlight(k); set(guides,'XData',[k k]);
  failed=G.frame(~G.recognized);
  note='';
  if ~isempty(failed)
   note=sprintf('   识别失败帧 %s',strtrim(sprintf('%d ',failed)));
   if numel(failed)>5, note=sprintf('   %d 帧识别失败，见表格',numel(failed)); end
  end
  if compensate&&~G.has_motion(k), note='   本帧无公共位移，补偿坐标留空'; end
  s=sprintf('Z %+.3g mm · %s    帧 %d · %s    原始 SD (%.3f, %.3f) px%s', ...
   Z.z(selected),char(Z.state(selected)),k,char(G.state(k)),Z.sd_u(selected),Z.sd_v(selected),note);
  set(msg,'String',s,'TooltipString',[s '   SD 取保留帧原始 U、V 坐标的标准差，切换补偿显示不会改变该值。']);
 end
end
