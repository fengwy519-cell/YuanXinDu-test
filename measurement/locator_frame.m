function [centers,stats,reason]=locator_frame(I,seed,r,dn)
% Columns of centers: u,v and radial RMS. Row 1 reproduces V0.9.7 strictly.
[v,~,a]=edge_profile(I,seed,r,dn);
centers=nan(4,3); stats=nan(1,13); reason="剖面缺失或低对比";
if isempty(a), return; end
t=a.t; w=t(end); p=a.p; g=a.g; l=a.l; h=a.h;
half=a.good&isfinite(p)&abs(p)<.8*w;
width=half&l<p&p<h&isfinite(h-l);
glob=isfinite(g)&abs(g)<.8*w;
joint=a.joint&circshift(a.joint,36);
stats(1:5)=[nnz(a.good) nnz(half) nnz(width) nnz(width&glob) nnz(joint)];
if nnz(a.good)<54, return; end
if nnz(half)<54
 reason="半高交点不足";
elseif nnz(width)<54
 reason="20%或80%交点不足";
elseif nnz(width&glob)<54
 reason="全局交点不足";
elseif nnz(joint)<54
 reason="对向径线不足";
else
 reason="通过"; centers(1,1:2)=seed+v(4:5);
end
% Directional backgrounds in sensor axes and transition widths.
for j=1:4
 k=width&(a.dirs*a.dirs(1+(j-1)*18,:)'>=.9);
 if nnz(k)>=3
  stats(5+j)=median(a.hi(k)); stats(9+j)=median(h(k)-l(k));
 end
end
[x,valid]=peak_gradient(a.I,t);
[y,fit]=fit_esf(a.I,t,p,h-l);
values=[p x y]; masks=[half a.good&valid a.good&fit];
for j=1:3
 k=masks(:,j)&circshift(masks(:,j),36);
 if nnz(k)<54, continue; end
 X=[ones(nnz(k),1) a.dirs(k,:)]; d=values(k,j);
 b=X\d;
 centers(j+1,:)=[seed+b(2:3)' sqrt(mean((d-X*b).^2))];
end
end

function [p,ok]=peak_gradient(F,t)
% Smooth over ~1 px before locating the positive derivative maximum.
dt=t(2)-t(1); x=-ceil(3/dt):ceil(3/dt); b=exp(-.5*(dt*x).^2); b=b/sum(b);
v=conv2(F,b,'same'); D=(v(:,3:end)-v(:,1:end-2))/(2*dt);
D(:,abs(t(2:end-1))>t(end)-3-dt)=-Inf;
[m,j]=max(D,[],2); idx=sub2ind(size(D),(1:size(D,1))',j);
s=size(D,1); left=D(max(idx-s,1)); right=D(min(idx+s,numel(D)));
d=left-2*m+right; p=reshape(t(j+1),[],1)+dt*.5.*(left-right)./d;
ok=isfinite(p)&m>0&d<0&abs(p)<.8*t(end);
end

function [p,ok]=fit_esf(F,t,p,width)
% Fit offset + amplitude * Gaussian CDF. Project out both linear parameters
% at every iteration. Bounded Gauss-Newton updates on centre and log sigma.
w=t(end); sigma=max(.5,min(w,width/1.683));
for j=1:8
 z=(t-p)./sigma; G=.5*(1+erf(z/sqrt(2))); H=G-mean(G,2);
 ss=sum(H.^2,2); amp=sum(H.*F,2)./ss;
 e=F-mean(F,2)-amp.*H;
 if j==8, break; end
 a=-amp.*exp(-.5*z.^2)/sqrt(2*pi); b=a.*z; a=a./sigma;
 a=a-mean(a,2)-H.*(sum(a.*H,2)./ss);
 b=b-mean(b,2)-H.*(sum(b.*H,2)./ss);
 aa=sum(a.^2,2); ab=sum(a.*b,2); bb=sum(b.^2,2);
 det=aa.*bb-ab.^2; u=sum(a.*e,2); v=sum(b.*e,2);
 dp=(bb.*u-ab.*v)./det; ds=(aa.*v-ab.*u)./det;
 p=p+max(-2,min(2,dp)); sigma=sigma.*exp(max(-.4,min(.4,ds)));
end
ok=isfinite(p)&abs(p)<.8*w&amp>.45&amp<2.5&sigma>.25&sigma<1.2*w& ...
 sqrt(mean(e.^2,2))<.10&abs(dp)<.1&abs(ds)<.1;
end
