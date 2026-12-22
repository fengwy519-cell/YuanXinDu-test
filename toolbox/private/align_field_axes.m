function align_field_axes(ax)
% Run after sgtitle. Equal data units can leave margins inside the vector axes.
drawnow;
v=ax(3); limits=xlim(v); ticks=xticks(v);
p=getpixelposition(v);
width=min(p(3),p(4)*diff(limits)/diff(ylim(v)));
left=p(1)+(p(3)-width)/2;
for j=1:2
 a=ax(j);
 xlim(a,limits); xticks(a,ticks);
 units=a.Units; a.Units='pixels';
 pos=a.Position; pos([1 3])=[left width];
 a.Position=pos; a.Units=units;
end
end
