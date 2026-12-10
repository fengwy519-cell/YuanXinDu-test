function [uv,ok,reason]=fit_binary_centroid(I,u,v,r,margin,c)
% Threshold half local contrast, retain center-connected filled outer disk.
uv=[NaN NaN]; ok=false; reason='boundary';
a=ceil(r+margin+6); x=max(1,round(u)-a):min(size(I,2),round(u)+a);
y=max(1,round(v)-a):min(size(I,1),round(v)+a);
[X,Y]=meshgrid(x-u,y-v); D=hypot(X,Y); J=double(I(y,x));
if min([u-.5,size(I,2)+.5-u,v-.5,size(I,1)+.5-v])<r+margin, return; end
bg=D>r+margin+1; core=D<0.8*r;
b=median(J(bg)); lo=sort(J(core)); dark=lo(max(1,ceil(.2*numel(lo))));
if b-dark<c.min_contrast*max(1,b), reason='contrast'; return; end
bw=imfill(J<b-c.binary_fraction*(b-dark) & D<=r+margin,'holes');
S=regionprops(bw,'Area','Centroid','Perimeter');
if isempty(S), reason='no_component'; return; end
[~,k]=max([S.Area]); q=S(k); rr=sqrt(q.Area/pi);
uv=q.Centroid+[x(1)-1 y(1)-1];
ok=abs(rr-r)<0.25*r && norm(uv-[u v])<=c.max_shift_px && 4*pi*q.Area/max(eps,q.Perimeter^2)>0.75;
reason='ok'; if ~ok, reason='component_geometry'; end
end
