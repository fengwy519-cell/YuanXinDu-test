function [v,profile,ray]=edge_profile(I,uv,r,dn)
% Sensor coordinates, V positive downwards. Identical rays for both thresholds.
% Return displacements relative to the archived centre, never move the ROI.
v=nan(1,19); profile=nan(4,81); ray=[];
phi=(0:71)'*pi/36; dirs=[cos(phi) sin(phi)];
w=min(20,.43*r); t=linspace(-w,w,81);
if w<4, return; end
x=uv(1)+dirs(:,1)*(r+t); y=uv(2)+dirs(:,2)*(r+t);
% Restrict conversion to the local crop. Missing flanks stay NaN.
a=max(1,floor(min(x(:)))); b=min(size(I,2),ceil(max(x(:))));
c=max(1,floor(min(y(:)))); d=min(size(I,1),ceil(max(y(:))));
J=interp2(double(I(c:d,a:b)),x-a+1,y-c+1,'linear',NaN);
lo=median(J(:,1:7),2); hi=median(J(:,end-6:end),2);
span=hi-lo; good=isfinite(span)&span>0;
if nnz(good)<54&&nargout<3, return; end
if ~any(good), return; end
good=good&span>.3*median(span(good));
F=(J-lo)./span;
p=crossing(F,.5,t); g=crossing(J,dn,t);
l=crossing(F,.2,t); h=crossing(F,.8,t);
ok=good&isfinite(p+g+l+h)&l<p&p<h&abs(p)<.8*w&abs(g)<.8*w;
if nargout>2
 ray=struct('I',F,'t',t,'dirs',dirs,'lo',lo,'hi',hi,'good',good, ...
  'p',p,'g',g,'l',l,'h',h,'joint',ok);
end
k=ok&circshift(ok,36); v(1)=nnz(k);
if nnz(k)<54, return; end
D=dirs(k,:); X=[ones(nnz(k),1) D];
% Uniform azimuth: first harmonic of radial displacement, plus radius change.
coef=X\[g(k) p(k)];
v(2:7)=[coef(2:3,1)' coef(2:3,2)' r+coef(1,:)]; v(8)=median(h(k)-l(k));
for j=1:4
 s=k&dirs*dirs(1+18*(j-1),:)'>=.90;
 if nnz(s)<3, continue; end
 profile(j,:)=median(J(s,:),1);
 v(8+j)=median(hi(s)); v(12+j)=median(h(s)-l(s));
end
v(17:19)=[median(lo(k)) median(hi(k)) w];
end

function a=crossing(J,level,t)
% Nearest outward rising crossing. Flat or absent edges cannot be extrapolated.
l=J(:,1:end-1); h=J(:,2:end);
ok=l<=level&h>level;
dist=abs((t(1:end-1)+t(2:end))/2)+zeros(size(l)); dist(~ok)=Inf;
[m,j]=min(dist,[],2); i=sub2ind(size(l),(1:numel(j))',j);
a=reshape(t(j),[],1)+(t(2)-t(1))*(level-l(i))./(h(i)-l(i));
a(~isfinite(m))=NaN;
end
