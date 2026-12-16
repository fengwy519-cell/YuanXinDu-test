function [scale,ref]=field_vectors(ax,P,W)
% Same physical length per mrad in both axes, including the reference arrow.
hold(ax,'on'); grid(ax,'on');
span=max([max(P.x)-min(P.x),max(P.y)-min(P.y),1]);
peak=max(hypot(P.rel_tx,P.rel_ty));
if peak<1e-9, ref=1; else
 unit=10^floor(log10(peak));
 ref=unit*max([.5 1 2 5].*([.5 1 2 5]<=peak/unit));
end
scale=.046*span/max(peak,ref);
u=scale*P.rel_tx; v=scale*P.rel_ty;
left=min([P.x;P.x+u])-.025*span;
right=max([P.x;P.x+u])+.025*span;
bottom=min([P.y;P.y+v])-.02*span;
top=max([P.y;P.y+v])+.035*span;
axis(ax,'equal'); xlim(ax,[left right]); ylim(ax,[bottom top+.023*span]);
ink=[.08 .18 .3];
quiver(ax,P.x,P.y,u,v,0,'Color',ink,'LineWidth',1.2,'MaxHeadSize',.65);
x=left+.018*span;
quiver(ax,x,top,scale*ref,0,0,'Color',ink,'LineWidth',1.6,'MaxHeadSize',.55);
text(ax,x+scale*ref,top,sprintf('  %g mrad',ref),'FontSize',10,'VerticalAlignment','middle');
plot(ax,W.x,W.y,'rs','MarkerSize',12,'LineWidth',1.6);
xlabel(ax,'视场位置 X (mm)'); ylabel(ax,'视场位置 Y (mm)');
end
