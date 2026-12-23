function [center,widths,radius,nrays]=locator_frame(I,seed,r)
% Subpixel ESF centre, radial RMS, and four directional 20-80% widths.
nrays=0; radius=NaN; center=nan(1,3); widths=nan(1,4);
a=edge_profile(I,seed,r);
if isempty(a)||nnz(a.good)<54, return; end
t=a.t; p=a.p; l=a.l; h=a.h;
width=a.good&isfinite(p)&abs(p)<.8*t(end)&l<p&p<h&isfinite(h-l);
for j=1:4
 k=width&(a.dirs*a.dirs(1+(j-1)*18,:)'>=.9);
 if nnz(k)>=3, widths(j)=median(h(k)-l(k)); end
end
[y,fit]=fit_esf(a.I,t,p,h-l);
valid=a.good&fit;
k=valid&circshift(valid,36);
nrays=nnz(k);
if nrays<54, return; end
X=[ones(nnz(k),1) a.dirs(k,:)]; d=y(k);
b=X\d;
radius=r+b(1);
center=[seed+b(2:3)' sqrt(mean((d-X*b).^2))];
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
