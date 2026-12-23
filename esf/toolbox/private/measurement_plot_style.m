function palette=measurement_plot_style(fig)
% Figure-local defaults only. Never change the user's root preferences.
persistent font
if isempty(font)
 preferred={'Microsoft YaHei','Microsoft YaHei UI','SimHei','SimSun','PingFang SC','Heiti SC','Noto Sans CJK SC','Noto Sans SC','WenQuanYi Micro Hei','Arial Unicode MS'};
available=listfonts; font='';
for k=1:numel(preferred)
 ix=find(strcmpi(available,preferred{k}),1);
 if ~isempty(ix), font=available{ix}; break; end
end

 if isempty(font)
  font=get(groot,'DefaultAxesFontName');
  warning('未找到常用中文字体。若出现方框，请安装微软雅黑或 Noto Sans CJK SC 后重启 MATLAB。');
 end
end
palette=[0 91 155;210 91 21;0 128 109;129 77 162;170 43 82;136 105 0;68 114 127]/255;
set(fig,'DefaultAxesFontName',font,'DefaultTextFontName',font, ...
 'DefaultUicontrolFontName',font,'DefaultAxesColorOrder',palette, ...
 'DefaultAxesFontSize',11,'DefaultAxesGridAlpha',.14, ...
 'DefaultLineLineWidth',1.2,'DefaultAxesBox','on','Color','w');
end
