function ray=edge_profile(I,uv,r)
% Local 72-ray samples and starting estimates for the ESF fit.
ray=[];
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
if ~any(good), return; end
good=good&span>.3*median(span(good));
F=(J-lo)./span;
ray=struct('I',F,'t',t,'dirs',dirs,'good',good, ...
 'p',crossing(F,.5,t),'l',crossing(F,.2,t),'h',crossing(F,.8,t));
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
