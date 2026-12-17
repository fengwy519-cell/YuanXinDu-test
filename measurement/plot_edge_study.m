function plot_edge_study(s)
% Regenerate figures directly from study.mat.
if nargin==0
 [name,path]=uigetfile('study.mat','选择 07 中的 study.mat');
 if isequal(name,0), return; end
 a=load(fullfile(path,name),'s'); s=a.s; s.output=path;
end
P=s.Points; M=s.Modes; L=s.Edges;
f=page('解算对照'); ax=axes(f,'Position',[0 0 1 1],'Visible','off');
axis(ax,[0 1 0 1]); hold(ax,'on');
put(.025,.95,'全视场相对远心度与条件扩展不确定度   (mrad，k = 2)',19);
cols=[.025 .22 .30 .40 .50 .62 .74];
lineText(.87,{'解算方案','点数','最少配对','X 跨度','T','条件 U','最大差点对或限制'});
for i=1:height(M)
 msg=M.reason(i); if M.valid(i), msg=M.worst(i); end
 parts={char(M.mode(i)+"  "+M.label(i)),num(M.points(i)),num(M.min_pairs(i)), ...
  num(M.xmax(i)-M.xmin(i)),num(M.T_mrad(i)),num(M.U_k2_mrad(i)),char(msg)};
 if ~M.valid(i), parts{7}=''; end
 y=.80-.065*(i-1); lineText(y,parts);
 if ~M.valid(i), put(.50,y,char(msg),12); end
end
put(.025,.335,'Y 向二次项中位数   (px/mm²)    三种定位采用相同有效层，包含单场未通过的观测',15);
cols=[.025 .14 .26 .40 .55 .70 .85];
lineText(.27,{'图案','观测数','原圆心','全局阈值','局部半高','焦面中位 mm','焦面数'});
for j=1:2
 k=string(P.type)=="A"+string(j)&isfinite(P.local_cy);
 lineText(.27-.063*j,{sprintf('A%d',j),num(nnz(k)),med(P.base_cy(k)),med(P.global_cy(k)), ...
  med(P.local_cy(k)),med(P.focus_mm(k)),num(nnz(isfinite(P.focus_mm(k))))});
end
msg="X 跨度单位 mm    |    原图处理  "+string(s.image_status);
if strlength(msg)>65, msg=extractBefore(msg,62)+"…"; end
put(.025,.056,msg,12);
export_measurement_png(f,fullfile(s.output,'01_解算与定位对照.png'));
f=page('空间分布'); tiledlayout(f,2,3,'Padding','compact');
for j=1:4
 nexttile; hold on; grid on;
 keys={'x','y','u_ref','v_ref'}; labels={'全场 X (mm)','全场 Y (mm)','传感器 U (px)','传感器 V (px)'};
 for typ=["A1","A2"]
  k=string(P.type)==typ&P.analyzed; plot(P.(keys{j})(k),P.cy_px_mm2(k),'o','DisplayName',char(typ));
 end
 xlabel(labels{j}); ylabel('Y 二次项 (px/mm²)'); legend('Location','best');
end
nexttile; O=s.Overlap; plot(O.du,O.dcy,'o'); grid on; xlabel('同名图案 U 位置变化 (px)'); ylabel('Y 二次项变化 (px/mm²)');
nexttile; k=isfinite(P.focus_mm);
if any(k), scatter(P.x(k),P.y(k),40,P.focus_mm(k),'filled'); colorbar;
else, text(.3,.5,'无可用焦面估计'); end
xlabel('全场 X (mm)'); ylabel('全场 Y (mm)'); title('局部最锐位置 (mm)');
sgtitle('图案类型、位置与圆心轨迹弯曲');
export_measurement_png(f,fullfile(s.output,'02_位置与焦面.png'));
if isempty(L), return; end
f=page('灰度对照'); tiledlayout(f,2,3,'Padding','compact');
for j=1:2
 k=string(P.type)=="A"+string(j)&isfinite(P.local_cy);
 nexttile; hold on; grid on;
 plot(P.global_cy(k),P.local_cy(k),'o'); lim=xlim; plot(lim,lim,'k:');
 xlabel('全局阈值'); ylabel('局部半高'); title(sprintf('A%d  Y 二次项 (px/mm²)',j));
end
nexttile; plot(P.zero_shift_mrad,P.focus_shift_mrad,'o'); grid on;
xlabel('零面导数与原倾角之差 (mrad)'); ylabel('焦面导数与原倾角之差 (mrad)');
for i=reshape(find(P.worst),1,[])
 k=find(L.fov==P.fov(i)&L.id==P.id(i)&isfinite(L.width_px)); [z,ix]=sort(L.z(k)); k=k(ix);
 nexttile; hold on; grid on;
 plot(z,[L.top_width(k) L.bottom_width(k) L.left_width(k) L.right_width(k)],'-o');
 xlabel('Z (mm)'); ylabel('20% 至 80% 边缘宽度 (px)'); legend('上','下','左','右','Location','best');
 title(sprintf('F%d / ID%d',P.fov(i),P.id(i)));
end
nexttile; hold on; grid on;
for i=reshape(find(P.worst),1,[])
 k=find(L.fov==P.fov(i)&L.id==P.id(i)&isfinite(L.width_px)); [z,ix]=sort(L.z(k)); k=k(ix);
 plot(z,L.bottom_dn(k)-L.top_dn(k),'-o','DisplayName',sprintf('F%d / ID%d',P.fov(i),P.id(i)));
end
xlabel('Z (mm)'); ylabel('下侧与上侧背景灰度差 (DN)'); legend('Location','best');
sgtitle('灰度定位、倾角变化与原最大差点对的外圆边缘');
export_measurement_png(f,fullfile(s.output,'03_灰度与倾角.png'));
f=page('径向剖面'); tiledlayout(f,2,3,'Padding','compact');
for i=reshape(find(P.worst),1,[])
 k=find(L.fov==P.fov(i)&L.id==P.id(i)&isfinite(L.width_px)); [z,ix]=sort(L.z(k)); k=k(ix);
 if isempty(k), continue; end
 [~,j]=min(abs(z));
 for a=reshape(k([1 j end]),1,[])
  nexttile; w=L.half_span(a); plot(linspace(-w,w,81),squeeze(s.profiles(a,:,:))'); grid on;
  xlabel('距参考半径的距离 (px)'); ylabel('灰度 (DN)'); legend('右','下','左','上','Location','best');
  title(sprintf('F%d / ID%d    Z %g mm',P.fov(i),P.id(i),L.z(a)));
 end
end
sgtitle('原最大差点对的径向灰度剖面');
export_measurement_png(f,fullfile(s.output,'04_径向灰度.png'));
 function put(x,y,t,sz)
  text(ax,x,y,t,'FontSize',sz,'Interpreter','none','Color',[.07 .2 .32]);
 end
 function lineText(y,items)
  for m=1:numel(items), put(cols(m),y,items{m},13); end
 end
end
function f=page(label)
f=figure('Name',label,'NumberTitle','off','Color','w','Position',[35 45 1250 690]);
measurement_plot_style(f);
end
function s=num(x)
if ~isfinite(x), s='—'; else, s=sprintf('%.5g',x); end
end
function s=med(x)
if isempty(x), s='—'; else, s=num(median(x,'omitnan')); end
end
