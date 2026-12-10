function [uv,ok,reason]=fit_gray_centroid(I,u,v,r,margin,c)
% Fixed circular aperture; signed background-subtracted weights avoid clipping noise bias.
uv=[NaN NaN]; ok=false; reason='boundary';
a=ceil(r+margin+6); x=round(u)+(-a:a); y=round(v)+(-a:a);
if min(x)<1 || max(x)>size(I,2) || min(y)<1 || max(y)>size(I,1), return; end
[X,Y]=meshgrid(x-u,y-v); D=hypot(X,Y); J=double(I(y,x));
ap=D<=r+margin; bg=D>r+margin+1 & D<=r+margin+5;
A=[ones(nnz(bg),1),X(bg),Y(bg)]; b=J(bg);
if numel(b)<20, reason='background'; return; end
for k=1:3
 beta=A\b; e=b-A*beta; s=max(1,1.4826*median(abs(e-median(e))));
 keep=abs(e-median(e))<=3*s;
 if nnz(keep)<20, reason='background'; return; end
 A=A(keep,:); b=b(keep);
end
beta=A\b; B=beta(1)+beta(2)*X+beta(3)*Y;
W=B-J; w=W(ap); mass=sum(w);
if mass<=0 || mass/nnz(ap)<c.min_contrast*max(1,median(B(ap)))
 reason='contrast'; return
end
uv=[u+sum(X(ap).*w)/mass,v+sum(Y(ap).*w)/mass];
ok=all(isfinite(uv)) && norm(uv-[u v])<=c.max_shift_px;
reason='ok'; if ~ok, reason='shift'; end
end
