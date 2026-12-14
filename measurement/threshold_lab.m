function [cfg,offsets,accepted]=threshold_lab(file,cfg,offsets)
% Interactive threshold tuning, fixed reference IDs. Use settings returns
% the chosen cfg; closing/cancel leaves input cfg unchanged.
if nargin<2, cfg=cfg_raw_measurement(); end
if nargin<3||isempty(offsets), offsets=-2000:500:2000; end
accepted=false;
if nargin<1||isempty(file)
 file=uigetdir(pwd,'Select raw TIFF folder'); if isequal(file,0), return; end;
end
d=cfg_raw_measurement(); for k=fieldnames(d)', if ~isfield(cfg,k{1}), cfg.(k{1})=d.(k{1}); end; end
original=cfg; originalOffsets=offsets;
if isfolder(file), [paths,x,cfg]=threshold_folder_files(file,cfg); else, paths={file}; x=cfg.x_mm(1); end
c=cfg; referenceCfg=c; active=1; file=paths{active}; [P,info]=threshold_reference(file,referenceCfg);
refs=cell(size(paths)); infos=refs; refs{active}=P; infos{active}=info;
np=height(P); nf=numel(info); page=(find(c.z_mm==0,1)-1)*c.nframe+ceil(c.nframe/2);
methods={'isodata','otsu','fixed'}; bins=[256 1024 4096 65536];
f=figure('Name','Threshold / center laboratory','NumberTitle','off','Color','w','Position',[80 70 1150 720],'CloseRequestFcn',@cancel);
ax0=axes('Parent',f,'Position',[.05 .69 .90 .24]);
ax1=axes('Parent',f,'Position',[.06 .39 .38 .26]); ax2=axes('Parent',f,'Position',[.54 .39 .38 .26]);
colormap(f,gray(256));
labels=arrayfun(@(i)sprintf('ID %d | %s',P.id(i),char(P.type(i))),1:np,'UniformOutput',false);
mk=@(s,pos)uicontrol(f,'Style','text','String',s,'Units','normalized','Position',pos,'BackgroundColor','w','HorizontalAlignment','left');
mk('FOV',[.04 .345 .07 .035]); fv=uicontrol(f,'Style','popupmenu','String',arrayfun(@(i)sprintf('FOV %d | X=%+g',i,x(i)),1:numel(paths),'UniformOutput',false),'Units','normalized','Position',[.12 .345 .25 .04],'Callback',@switch_fov);
mk('Pattern',[.04 .295 .10 .035]); pick=uicontrol(f,'Style','popupmenu','String',labels,'Units','normalized','Position',[.14 .295 .21 .04],'Callback',@refresh);
mk('Page',[.38 .295 .07 .035]); pg=uicontrol(f,'Style','slider','Min',1,'Max',max(2,nf),'Value',page,'SliderStep',[1/max(1,nf-1),min(1,10/max(1,nf-1))],'Units','normalized','Position',[.45 .295 .35 .035],'Callback',@refresh);
pe=uicontrol(f,'Style','edit','String',num2str(page),'Units','normalized','Position',[.81 .295 .10 .04],'Callback',@page_edit);
mk('Method',[.04 .245 .10 .035]); met=uicontrol(f,'Style','popupmenu','String',methods,'Value',find(strcmpi(c.threshold_method,methods),1),'Units','normalized','Position',[.14 .245 .17 .045],'Callback',@refresh);
mk('IsoData bins',[.34 .245 .12 .035]); bi=uicontrol(f,'Style','popupmenu','String',{'256','1024','4096','65536'},'Value',find(bins==c.threshold_hist_bins,1),'Units','normalized','Position',[.46 .245 .13 .045],'Callback',@refresh);
mk('Median size',[.64 .245 .12 .035]); de=uicontrol(f,'Style','popupmenu','String',{'1 (off)','3','5'},'Value',1+double(c.denoise_median_size>=3)+double(c.denoise_median_size>=5),'Units','normalized','Position',[.77 .245 .14 .045],'Callback',@refresh);
mk('Offset / fixed DN',[.04 .18 .19 .035]); sl=uicontrol(f,'Style','slider','Min',-65535,'Max',65535,'Value',0,'Units','normalized','Position',[.23 .18 .55 .035],'Callback',@slider_changed);
ed=uicontrol(f,'Style','edit','String','0','Units','normalized','Position',[.80 .18 .12 .04],'Callback',@offset_edit);
mk('Scan delta DN (vector)',[.04 .13 .22 .035]); se=uicontrol(f,'Style','edit','String',mat2str(offsets),'Units','normalized','Position',[.26 .13 .65 .04]);
st=mk('',[.04 .055 .92 .075]); st.FontName='FixedWidth'; st.FontSize=10;
uicontrol(f,'Style','pushbutton','String','Use settings','Units','normalized','Position',[.69 .01 .13 .05],'Callback',@accept);
uicontrol(f,'Style','pushbutton','String','Cancel','Units','normalized','Position',[.83 .01 .10 .05],'Callback',@cancel);
lastmode=0; chosen=false; refresh([],[]); uiwait(f);
accepted=chosen;
if chosen, cfg=c; else, cfg=original; offsets=originalOffsets; end
if ishandle(f), delete(f); end
 function switch_fov(~,~)
  next=get(fv,'Value');
  try
   if isempty(refs{next}), [refs{next},infos{next}]=threshold_reference(paths{next},referenceCfg); end
  catch ME, set(fv,'Value',active); errordlg(ME.message,'Reference detection'); return; end
  active=next; file=paths{active}; P=refs{active}; info=infos{active}; np=height(P); nf=numel(info);
  labels=arrayfun(@(i)sprintf('ID %d | %s',P.id(i),char(P.type(i))),1:np,'UniformOutput',false);
  set(pick,'Value',1,'String',labels); set(pg,'Max',max(2,nf),'Value',min(nf,page)); refresh([],[]);
 end
 function select_on_map(~,~)
  pt=get(ax0,'CurrentPoint'); [~,i]=min(hypot(P.u-pt(1,1),P.v-pt(1,2))); set(pick,'Value',i); refresh([],[]);
 end
 function page_edit(~,~)
  v=str2double(get(pe,'String')); if isfinite(v), set(pg,'Value',min(nf,max(1,round(v)))); end; refresh([],[]);
 end
 function slider_changed(~,~)
  v=round(get(sl,'Value')); set(ed,'String',num2str(v)); refresh([],[]);
 end
 function offset_edit(~,~)
  v=str2double(get(ed,'String'));
  if isfinite(v), set(sl,'Value',min(get(sl,'Max'),max(get(sl,'Min'),round(v)))); end
  refresh([],[]);
 end
 function refresh(~,~)
  page=min(nf,max(1,round(get(pg,'Value')))); set(pg,'Value',page); set(pe,'String',num2str(page));
  mode=get(met,'Value'); c.threshold_method=methods{mode}; c.threshold_hist_bins=bins(get(bi,'Value')); c.denoise_median_size=2*get(de,'Value')-1;
  if mode~=lastmode
   if mode==3, lo=0; hi=65535; v=c.threshold_fixed_dn;
   else, lo=-65535; hi=65535; v=c.threshold_offset_dn; end
   set(sl,'Min',lo,'Max',hi,'Value',min(hi,max(lo,v)),'SliderStep',[min(1,50/(hi-lo)) min(1,500/(hi-lo))]); lastmode=mode;
  end
  v=round(get(sl,'Value')); set(ed,'String',num2str(v)); if mode==3, c.threshold_fixed_dn=v; else, c.threshold_offset_dn=v; end
  I=imread(file,page,'Info',info); [B,t,J,t0]=binarize_raw_frame(I,c);
  p=P(get(pick,'Value'),:);
  cla(ax0); h0=imagesc(ax0,I); axis(ax0,'image'); set(ax0,'YDir','reverse'); hold(ax0,'on'); set(h0,'ButtonDownFcn',@select_on_map);
  for k0=1:height(P)
   col='y'; if P.id(k0)==p.id, col='g'; end
   h1=text(ax0,P.u(k0),P.v(k0),sprintf('%d',P.id(k0)),'Color',col,'FontWeight','bold','HorizontalAlignment','center','FontSize',9,'ButtonDownFcn',@select_on_map);
   aa=0:.12:2*pi; h2=plot(ax0,P.u(k0)+P.r(k0)*cos(aa),P.v(k0)+P.r(k0)*sin(aa),col,'LineWidth',1,'ButtonDownFcn',@select_on_map);
  end
  title(ax0,sprintf('FOV %d | X=%+g mm | fixed reference IDs (click image to select)',active,x(active)));
  a=ceil(1.65*p.r+c.max_shift_px+5);
  x=max(1,round(p.u)-a):min(size(I,2),round(p.u)+a); y=max(1,round(p.v)-a):min(size(I,1),round(p.v)+a);
  [uo,oko,why,ro,rms]=fit_mask_center(B,p.u,p.v,p.r,c,'outer');
  [ub,okb,whyb,rb]=fit_mask_center(B,p.u,p.v,p.r,c,'binary');
  cla(ax1); imagesc(ax1,x,y,J(y,x)); axis(ax1,'image'); set(ax1,'YDir','reverse'); title(ax1,sprintf('Gray | median %d',c.denoise_median_size));
  cla(ax2); imagesc(ax2,x,y,~B(y,x),[0 1]); axis(ax2,'image'); set(ax2,'YDir','reverse'); hold(ax2,'on');
  a0=linspace(0,2*pi,200);
  for ax=[ax1 ax2]
   hold(ax,'on');
   if oko, plot(ax,uo(1)+ro*cos(a0),uo(2)+ro*sin(a0),'g-'); plot(ax,uo(1),uo(2),'g+','MarkerSize',12,'LineWidth',1.5); end
   if okb, plot(ax,ub(1),ub(2),'r+','MarkerSize',10,'LineWidth',1.5); end
   xlim(ax,[x(1)-.5 x(end)+.5]); ylim(ax,[y(1)-.5 y(end)+.5]);
  end
  title(ax2,sprintf('Mask | T = %.1f DN',t));
  iz=ceil(page/c.nframe); k=mod(page-1,c.nframe)+1;
  set(st,'String',sprintf('Z=%+.3f mm | frame %d | page %d | baseline threshold %.1f DN\nOuter: [%10.4f %10.4f] r=%.3f RMS=%.4f | %s\nBinary: [%10.4f %10.4f] r=%.3f | %s | delta=%.4f px',c.z_mm(iz),k,page,t0,uo(1),uo(2),ro,rms,why,ub(1),ub(2),rb,whyb,norm(uo-ub)));
  drawnow;
 end
 function accept(~,~)
  txt=regexprep(strtrim(get(se,'String')),'[\[\],;]',' '); vals=sscanf(txt,'%f')';
  % Accept explicit vectors or a simple start:step:end expression, no eval.
  if contains(txt,':')
   tok=regexp(strtrim(txt),'^([+-]?[0-9]+)\s*:\s*([+-]?[0-9]+)\s*:\s*([+-]?[0-9]+)
 end
 function cancel(~,~)
  chosen=false; uiresume(f);
 end
end
,'tokens','once');
   if isempty(tok), errordlg('Use explicit DN values or start:step:end'); return; end
   v0=str2double(tok); if v0(2)==0||abs((v0(3)-v0(1))/v0(2))>1000, errordlg('Invalid scan step/range'); return; end
   vals=v0(1):v0(2):v0(3);
  else
   if ~isempty(regexp(txt,'[^0-9+\-\.\s]','once')), errordlg('Invalid scan vector'); return; end
  end
  vals=unique([0 vals]); if numel(vals)<3||any(~isfinite(vals))||any(abs(vals)>65535), errordlg('Need at least three finite offset values'); return; end
  dd=diff(vals); h=min(dd); has=false; for k=1:numel(vals), has=has||(any(abs(vals-vals(k)+h)<1e-8)&&any(abs(vals-vals(k)-h)<1e-8)); end
  if ~has, errordlg('Need symmetric triplet at minimum scan step'); return; end
  offsets=vals; chosen=true; uiresume(f);
 end
 function cancel(~,~)
  chosen=false; uiresume(f);
 end
end
