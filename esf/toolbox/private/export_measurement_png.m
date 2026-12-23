function export_measurement_png(fig,file)
% Shared export for report and diagnostic figures.
font=get(fig,'DefaultAxesFontName');
set(findall(fig,'-property','FontName'),'FontName',font);
set(findall(fig,'Type','legend'),'FontSize',10,'Box','off');
set(fig,'PaperPositionMode','auto','InvertHardcopy','off');
print(fig,file,'-dpng','-r180');
end
