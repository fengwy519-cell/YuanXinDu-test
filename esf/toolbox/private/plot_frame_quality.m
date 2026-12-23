function mark=plot_frame_quality(parent,d,selected,compensate,detail,jumpToZ,pickFrame)
% Display coordinates may change. Only the detector coordinates define gates.
F=d.F; Z=d.Z; n=d.nf;
if compensate, xy=F.corrected_delta; else, xy=F.raw_delta; end
limits=Z.frame_limit;
if ~compensate, limits(:)=NaN; end
extent=1.18*max([.01;abs(xy(isfinite(xy)));limits(isfinite(limits))]);
blue=[0 .34 .63]; amber=[.92 .46 .02]; red=[.8 .14 .14]; green=[0 .54 .35];
purple=[.46 .18 .68]; neutral=[.46 .5 .54];
msg=review_label(parent,[.015 .941 .97 .055],'','frameMessage');
if compensate
 key='紫十字 筛选坐标均值    虚框 U/V 限值';
else
 key='黑菱形 拟合均值    空菱形 保留帧均值未拟合';
end
if ~detail
 first=12*floor((selected-1)/12)+1;
 count=min(12,d.nz-first+1);
 nc=min(4,ceil(sqrt(count*1.3))); nr=ceil(count/nc);
 for h=1:count
  j=first+h-1; col=mod(h-1,nc); row=floor((h-1)/nc);
  pos=[(col+.16)/nc .115+.792*(nr-row-1)/nr .72/nc .555/nr];
  ax=chart(pos,sprintf('cloud%d',j));
  scatterGroup(ax,j,extent,false);
  shade=[.2 .26 .35]; status='';
  if ~Z.fit_used(j), shade=red; status=' 未用'; elseif Z.review(j), shade=amber; status=' 待查'; end
  if j==selected, set(ax,'LineWidth',1.7,'XColor',green,'YColor',green); end
  title(ax,sprintf('%+.3g mm   %d/%d%s',Z.z(j),Z.n(j),n,status),'Color',shade,'FontSize',9);
  if j==selected, current=ring(ax); end
  connect(ax,@(src,~)cloudClick(src,j));
 end
 review_label(parent,[.015 .002 .97 .074],['蓝点 帧保留    红叉 局部超限    橙圈 共同跳动    灰点 组停用    绿圈 当前帧    ' key],'cloudKey');
 mark=@selectCloud;
else
 rows=groupRows(selected); G=F(rows,:); v=xy(rows,:); lim=limits(selected,:);
 dist=hypot(v(:,1),v(:,2));
 bound=1.24*max([.01;abs(v(isfinite(v)));reshape(lim(isfinite(lim)),[],1)]);
 reason=review_label(parent,[.015 .873 .975 .068],'','frameReason');
 ax=chart([.074 .455 .345 .346],'frameCloud');
 scatterGroup(ax,selected,bound,true); current=ring(ax);
 currentText=text(ax,0,0,'','Color',green,'FontWeight','bold','FontSize',9, ...
  'VerticalAlignment','top','HorizontalAlignment','right','Tag','currentFrameNumber');
 title(ax,'相对同组中位数的圆心偏移','FontSize',9);
 xlabel(ax,'ΔU (px)'); ylabel(ax,'ΔV (px)');
 connect(ax,@(src,~)cloudClick(src,selected));
 guides=gobjects(1,3);
 coord=chart([.522 .704 .453 .104],'frameUV');
 plot(coord,G.frame,v(:,1),'o-','Color',blue,'MarkerSize',3);
 plot(coord,G.frame,v(:,2),'s-','Color',amber,'MarkerSize',3);
 plot(coord,G.frame,dist,'^-','Color',purple,'MarkerSize',3,'Tag','frameDistance');
 ylabel(coord,'偏移 (px)'); title(coord,'蓝 ΔU    橙 ΔV    紫 合成偏移','FontSize',9);
 guides(1)=series(coord,false);
 score=chart([.522 .55 .453 .092],'frameScore');
 plot(score,G.frame,G.ratio,'o-','Color',blue,'MarkerSize',3);
 plot(score,G.frame(G.stat_flag),G.ratio(G.stat_flag),'x','Color',red,'MarkerSize',8,'LineWidth',1.7);
 yline(score,1,'--','Color',red,'Tag','frameScoreLimit');
 ylim(score,[0 1.15*max([1;G.ratio(isfinite(G.ratio))])]);
 title(score,'筛选坐标的最大比值 · 大于 1 超限','FontSize',9); ylabel(score,'比值');
 guides(2)=series(score,false);
 circle=chart([.522 .405 .453 .085],'frameRMS');
 plot(circle,G.frame,G.circle_rms_px,'o-','Color',blue,'MarkerSize',3);
 if isempty(d.circle_limit)
  ylim(circle,[0 1.15*max([.01;G.circle_rms_px(isfinite(G.circle_rms_px))])]);
  ylabel(circle,'RMS (px)'); title(circle,'ESF 径向拟合残差','FontSize',9);
 else
  bad=G.circle_rms_px>d.circle_limit;
  plot(circle,G.frame(bad),G.circle_rms_px(bad),'x','Color',red,'MarkerSize',7);
  yline(circle,d.circle_limit,'--','Color',red,'Tag','circleLimit');
  ylim(circle,[0 1.15*max([.01;d.circle_limit;G.circle_rms_px(isfinite(G.circle_rms_px))])]);
  ylabel(circle,'RMS (px)'); title(circle,sprintf('单帧外圆 RMS · 限值 %g px',d.circle_limit),'FontSize',9);
 end
 guides(3)=series(circle,true);
 txt=review_label(parent,[.018 .306 .968 .052],['横轴为帧号    红叉 超限    橙圈 共同跳动    绿圈 当前帧    ' key],'frameKey');
 set(txt,'TooltipString','合成偏移 = √(ΔU² + ΔV²)。判定用扣除公共运动后两轴绝对偏移与各自限值的最大比值。');
 data=review_numbers([G.frame G.page v dist G.ratio G.circle_rms_px]);
 data(:,8)=cellstr(G.state); data(:,9)=yesno(G.in_fit); data(:,10)=yesno(G.has_motion);
 data(:,11:12)=review_numbers(G.corrected_delta);
 data(:,13:14)=review_numbers([G.u G.v]); data(~G.recognized,13:14)={'—'};
 tableObj=review_table(parent,[.012 .006 .974 .295],data, ...
  {'帧号','页码','ΔU px','ΔV px','合成 px','比值','径向 RMS px','帧状态','用于拟合','有补偿','筛选 ΔU','筛选 ΔV','原始 U','原始 V'}, ...
  [43 46 66 66 68 66 76 124 69 60 73 73 81 81],'frameTable');
 set(tableObj,'CellSelectionCallback',@tableClick);
 mark=@selectDetail;
end

 function cells=yesno(m)
  a=repmat("否",size(m)); a(m)="是"; cells=cellstr(a);
 end
 function ix=groupRows(j)
  ix=(j-1)*n+(1:n);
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
  obj=plot(a,NaN,NaN,'o','MarkerSize',12,'Color',green,'LineWidth',1.6);
 end
 function obj=series(a,ticks)
  xlim(a,[.5 n+.5]); if ~ticks, set(a,'XTickLabel',[]); end
  yl=ylim(a); ylim(a,yl);
  obj=line(a,[1 1],yl,'Color',green,'LineStyle',':','LineWidth',1.5);
  connect(a,@seriesClick);
 end
 function scatterGroup(a,j,bound,numbered)
  ix=groupRows(j); u=xy(ix,1); w=xy(ix,2); gate=limits(j,:);
  kept=F.stat_keep(ix); local=F.stat_flag(ix); shared=F.common_frame(ix);
  if all(isfinite(gate))
   plot(a,gate(1)*[-1 1 1 -1 -1],gate(2)*[-1 -1 1 1 -1],'--','Color',red,'Tag','frameBoundary');
  end
  plot(a,u,w,'.','Color',neutral,'MarkerSize',9);
  plot(a,u(kept),w(kept),'.','Color',blue,'MarkerSize',11);
  plot(a,u(shared),w(shared),'o','Color',amber,'MarkerSize',9);
  plot(a,u(local),w(local),'x','Color',red,'MarkerSize',8,'LineWidth',1.6);
  if any(kept)
   mu=[mean(u(kept)) mean(w(kept))];
   if compensate
    plot(a,mu(1),mu(2),'+','Color',purple,'MarkerSize',10,'LineWidth',1.6,'Tag','screenMean');
   else
    fill='none'; if Z.fit_used(j), fill='k'; end
    plot(a,mu(1),mu(2),'kd','MarkerFaceColor',fill,'MarkerSize',6,'Tag','rawMean');
   end
  end
  if numbered
   % Avoid burying the central cluster beneath twenty overlapping IDs.
   for i=find((local|shared)&isfinite(u)&isfinite(w))'
    text(a,u(i),w(i),sprintf(' %d',i),'FontSize',8,'VerticalAlignment','bottom');
   end
  end
  if ~any(isfinite(u)), text(a,0,0,'无可绘制坐标','HorizontalAlignment','center','FontSize',8); end
  axis(a,'equal'); xlim(a,[-bound bound]); ylim(a,[-bound bound]);
 end
 function cloudClick(a,j)
  pt=get(a,'CurrentPoint'); ix=groupRows(j);
  near=hypot(xy(ix,1)-pt(1,1),xy(ix,2)-pt(1,2));
  near(~isfinite(near))=Inf;
  [best,k]=min(near);
  if isfinite(best)&&detail, pickFrame(k); return; end
  if ~isfinite(best), k=[]; end
  if ~detail, jumpToZ(j,k); end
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
  set(msg,'String',sprintf('ΔU、ΔV 统一 ±%.3g px    标题为保留帧数 / 总帧数    识别失败 %d 帧    点击散点查看详情', ...
   extent,nnz(~F.recognized)));
 end
 function selectDetail(k)
  highlight(k); set(guides,'XData',[k k]);
  if G.recognized(k)
   set(currentText,'Position',[v(k,1) v(k,2) 0],'String',sprintf('%d ',k),'Visible','on');
  else
   set(currentText,'Visible','off');
  end
  t=Z.frame_limit(selected,:); a0=abs(G.corrected_delta(k,:));
  if ~G.recognized(k)
   detailText='未识别，无有效圆心';
  elseif ~Z.frame_verified(selected)
   detailText='与历史记录不一致，隐藏复算限值';
  elseif ~all(isfinite(t))
   detailText='有效帧不足 4 帧或无可用限值，未显示比值';
  else
   detailText=sprintf('筛选 |ΔU| %.4g / %.4g    |ΔV| %.4g / %.4g px（偏移 / 限值）',a0(1),t(1),a0(2),t(2));
  end
  if ~G.has_motion(k)&&G.recognized(k), detailText=[detailText '    零补偿']; end
  set(msg,'String',sprintf('Z %+.3g mm    帧 %d · %s    %s',Z.z(selected),k,char(G.state(k)),detailText));
  why=char(Z.why(selected));
  if Z.fit_used(selected)&&~Z.review(selected)
   why=sprintf('拟合圆心 (%.4f, %.4f) px    SD (%.4g, %.4g) px',Z.u(selected),Z.v(selected),Z.sd_u(selected),Z.sd_v(selected));
  end
  note=sprintf('%s    保留 %d/%d（至少 %d）    超限 %d（最多 %d）    %s', ...
   char(Z.state(selected)),Z.n(selected),n,d.c.min_frames,Z.n_flagged(selected),d.budget,why);
  tip=sprintf(['各轴限值取 %g px 与 %g × 1.4826 × 该轴绝对中位差的较大值。' ...
   '公共位移至少需 %d 个支持图案。公共位移超限且同方向票数达到 %.3g%% 时标记共同跳动。' ...
   '拟合使用保留帧原始圆心的均值。%s'],d.c.frame_floor_px,d.c.frame_mad_k,d.c.min_patterns,100*d.c.common_fraction,note);
  set(reason,'String',note,'TooltipString',tip);
 end
end
