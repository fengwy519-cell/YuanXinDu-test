function rgb=render_centroid_overlay(I,P,u,v,limits)
% Native pixel grid, RGB8 display only. Red cross = valid center;
% green dotted ring = fixed centroid aperture; yellow X = failed frame.
g=uint8(255*min(1,max(0,(double(I)-limits(1))/(limits(2)-limits(1)))));
rgb=repmat(g,1,1,3); H=size(I,1); W=size(I,2);
for p=1:height(P)
 if isfinite(u(p)) && isfinite(v(p))
  a=0:0.025:2*pi; a=a(mod(floor(a/0.12),2)==0);
  r=P.r(p)+P.margin(p);
  rgb=paint(rgb,round(P.u(p)+r*cos(a)),round(P.v(p)+r*sin(a)),[0 255 0],H,W);
  x=round(u(p)); y=round(v(p)); d=-7:7;
  rgb=paint(rgb,[x+d,repmat(x,1,15)],[repmat(y,1,15),y+d],[255 0 0],H,W);
 else
  x=round(P.u(p)); y=round(P.v(p)); d=-7:7;
  rgb=paint(rgb,[x+d,x+d],[y+d,y-d],[255 220 0],H,W);
 end
end
end
function rgb=paint(rgb,x,y,color,H,W)
good=x>=1 & x<=W & y>=1 & y<=H;
idx=sub2ind([H W],y(good),x(good));
for k=1:3, rgb(idx+(k-1)*H*W)=uint8(color(k)); end
end
