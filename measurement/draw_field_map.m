function colors=draw_field_map(ax,T,A,M,P,W,pal)
hold(ax,'on');
colors=pal(1+mod(T.fov-1,size(pal,1)),:);
scatter(ax,T.x,T.y,35,colors,'o','LineWidth',1.1);
scatter(ax,T.x(A.in_result),T.y(A.in_result),22,colors(A.in_result,:),'filled');
bad=A.status=="单场未通过"|A.status=="范围外";
plot(ax,T.x(bad),T.y(bad),'x','Color',[.4 .4 .4],'MarkerSize',9);
exc=A.status=="人工排除";
plot(ax,T.x(exc),T.y(exc),'s','Color',[.95 .42 0],'MarkerSize',10);
field_vectors(ax,P,W,T);
for i=1:height(M)
 k=ismember(T.obs,[M.obs_a(i) M.obs_b(i)]);
 text(ax,mean(T.x(k)),mean(T.y(k)),sprintf('  %d',M.match_id(i)), ...
  'FontSize',9,'Color',[.22 .22 .22],'VerticalAlignment','bottom');
end
end
