function [X,Y,draw,same,dx,dy,winner]=field_simulation(q,T,L,C,pair,c,plane)
% Same stream and multiplication order for both production and replay.
% Optional dx/dy are raw observation errors, before selection or bias fitting.
no=height(T); nz=numel(q.config.z_mm); n=size(C,1); raw=[T.tx T.ty];
Z=q.zstats; X=zeros(no,nz*numel(q.config.x_mm)); Y=X;
active=any(L~=0,1);
if nargout>4, active=T.ok'; end
for i=reshape(find(active),1,[])
 t=Z(Z.fov==T.fov(i)&Z.id==T.id(i)&Z.fit_used,:);
 [ok,iz]=ismember(t.z,q.config.z_mm(:)); assert(all(ok)&&height(t)>=3);
 dz=t.z-mean(t.z); ss=sum(dz.^2); w=dz/ss;
 h=1/height(t)+dz.^2/ss; assert(all(h<1));
 u=[t.u t.v]; e=u-mean(u,1)-dz*(w'*u);
 if nargin>=7&&~isempty(plane)
  [~,w,h,e]=edge_derivative(t.z,u,plane(i));
 end
 J=q.config.pixel_um*cos(raw(i,:)/1000).^2;
 a=(w./sqrt(1-h)).*(e*q.config.R').*J;
 col=(T.fov(i)-1)*nz+iz; X(i,col)=a(:,1)'; Y(i,col)=a(:,2)';
end
if nargout>4, X0=X; Y0=Y; end
X=L*X; Y=L*Y;
stream=RandStream('mt19937ar','Seed',c.seed);
G=randn(stream,size(X,2),c.draws);
A=C(:,1)+X*G; B=C(:,2)+Y*G;
best=-ones(1,c.draws); same=false(1,c.draws);
if nargout>6, winner=zeros(c.draws,2); end
for i=1:n-1
 ix=i+1:n;
 [v,j]=max((A(ix,:)-A(i,:)).^2+(B(ix,:)-B(i,:)).^2,[],1);
 change=v>best; best(change)=v(change);
 if nargout>6 && any(change)
  winner(change,1)=i; winner(change,2)=reshape(i+j(change),[],1);
 end
 same(change)=(i==pair(1))&(i+j(change)==pair(2));
end
draw=sqrt(best)/2;
if nargout>4, dx=X0*G; dy=Y0*G; end
end
