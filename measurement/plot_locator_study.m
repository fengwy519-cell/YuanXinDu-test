function plot_locator_study(s)
if nargin<1
 [fn,path]=uigetfile('locator.mat','选择 08 的 locator.mat'); if isequal(fn,0), return; end
 a=load(fullfile(path,fn),'s'); s=a.s; s.output=path;
end
S=s.Summary; P=s.Points; L=s.Layers; C=s.Correlation; H=s.Plane;
ids=["M0 原算法","M6a 严格半高","M6b 同帧原法","M6b 同帧半高","M6c 独立半高","最大梯度","扩散函数"];
f=page('圆心定位与全场解算'); ax=axes(f,'Position',[0 0 1 1],'Visible','off'); axis(ax,[0 1 0 1]); hold(ax,'on');
put(.03,.95,'圆心定位与全视场相对远心度    |    T、条件 U (k=2) 单位 mrad',18);
cols=[.03 .21 .29 .37 .46 .56 .66 .76];
line(.875,{'定位方案','A1','A2','去重点','最少配对','T','条件 U','最大差点对'});
for i=1:numel(ids)
 a=S(S.method==ids(i),:); y=.87-.063*i;
 t=num(a.T); u=num(a.U); if ~a.valid, t=''; u=''; end
 line(y,{char(ids(i)),num(a.A1),num(a.A2),num(a.points),num(a.min_pairs),t,u,char(a.worst)});
 if ~a.valid
  msg=a.reason; if strlength(msg)>36, msg=extractBefore(msg,35)+"…"; end
  put(.55,y,char(msg),11);
 end
end
put(.03,.36,'共同帧的 V 向二次项中位数 (px/mm²)    |    r 为下减上背景灰度差与二次项的相关系数',15);
cols=[.03 .15 .26 .39 .53 .68 .81];
line(.298,{'类型','观测数','原法','半高','梯度','扩散函数','r 原法 / 半高'});
D=table(); if ~isempty(C), D=C(C.axis=="v",:); end
for j=1:height(D)
 a=D(j,:);
 line(.30-.052*j,{char(a.type),num(a.n),num(a.base),num(a.half),num(a.gradient),num(a.esf),[num(a.r_base) ' / ' num(a.r_half)]});
end
put(.03,.057,'A1、A2 为独立重筛后的合格观测数。固定点集方案不重复计数。未通过方案不输出 T 和 U。',12);
export_measurement_png(f,fullfile(s.output,'01_定位与解算.png'));
f=page('灰度差与弯曲'); tiledlayout(f,2,3,'Padding','compact');
for key=["u","v"]
 for prefix=["","half_","gradient_"]
  nexttile; hold on; grid on;
  for typ=["A1","A2"]
   k=string(P.type)==typ;
   plot(P.("d"+key+"_dn")(k),P.(prefix+"c"+key)(k),'o','DisplayName',char(typ));
  end
  if key=="u", xlabel('右减左背景灰度 (DN)'); else, xlabel('下减上背景灰度 (DN)'); end
  ylabel(upper(key)+" 二次项 (px/mm²)"); legend('Location','best');
  if prefix=="", title('原圆心'); elseif prefix=="half_", title('局部半高'); else, title('最大梯度'); end
 end
end
sgtitle('相对边缘的灰度差与圆心轨迹弯曲'); export_measurement_png(f,fullfile(s.output,'02_灰度与弯曲.png'));
f=page('焦面与定位失败'); tiledlayout(f,2,2,'Padding','compact');
nexttile; scatter(P.x,P.focus_mm,26,P.fov,'filled'); xlabel('全场 X (mm)'); ylabel('最锐位置 (mm)'); grid on;
nexttile; scatter(P.x,P.focus_resid_mm,26,P.fov,'filled'); xlabel('全场 X (mm)'); ylabel('去平面残差 (mm)'); grid on;
if ~isempty(H)&&H.fov(1)==0
 title(sprintf('X / Y 倾斜 %.2f / %.2f mrad    RMS %.3f mm',H.x_mrad(1),H.y_mrad(1),H.rms_mm(1)));
end
nexttile; axis off; text(.01,.95,'原拟合层的严格半高失败记录（前 8 层）','FontSize',14);
lost=find(L.fit_used&L.strict<L.n);
if isempty(lost), text(.01,.7,'原拟合层无帧损失'); end
for j=1:min(8,numel(lost))
 a=L(lost(j),:); B=s.Failures;
 reason=unique(B.reason(B.fov==a.fov&B.id==a.id&B.z==a.z));
 text(.01,.94-.10*j,sprintf('F%d / ID%d   Z %g   %d/%d    %s',a.fov,a.id,a.z,a.strict,a.n,char(strjoin(reason,'、'))),'FontSize',11);
end
nexttile; axis off; text(.01,.95,sprintf('参考面与 T (mrad)     扰动 ±%.3g mm',s.step_mm),'FontSize',14);
text(.01,.80,'方法             零面       最锐面       负扰动      正扰动','FontSize',12);
for j=1:4
 lab=ids(j+3); if j==1, lab="原法"; end
 text(.01,.8-j*.14,lab,'FontSize',11);
 names=lab+[" 零面"," 最锐面"," 最锐面负扰动"," 最锐面正扰动"];
 for m=1:4
  v=S.T(S.method==names(m)); if isempty(v), v=NaN; end
  text(.23+(m-1)*.18,.8-j*.14,num(v),'FontSize',11);
 end
end
if isfield(s,'FocusRepeat')&&~isempty(s.FocusRepeat)&&s.FocusRepeat.method(1)=="original"
 text(.01,.09,sprintf('原算法最锐面定位重复性分量 %.4g mrad（单列）',s.FocusRepeat.u_focus_jackknife_mrad(1)),'FontSize',11);
end
sgtitle('焦面空间变化、严格半高失败原因与解算敏感性'); export_measurement_png(f,fullfile(s.output,'03_焦面与失败.png'));
 function put(x,y,t,sz)
  text(ax,x,y,t,'FontSize',sz,'Interpreter','none','Color',[.07 .2 .32]);
 end
 function line(y,items)
  for m0=1:numel(items), put(cols(m0),y,items{m0},13); end
 end
end
function f=page(name)
f=figure('Name',name,'NumberTitle','off','Color','w','Position',[35 45 1250 690]); measurement_plot_style(f);
end
function s=num(x)
if ~isfinite(x), s='—'; else, s=sprintf('%.4g',x); end
end
