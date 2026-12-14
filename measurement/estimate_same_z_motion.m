function [shift,ok,agree]=estimate_same_z_motion(ref,I,c)
% Independent grayscale registration. Two horizontal image halves must agree.
% Output current image translation relative to ref; never modify images.
shift=[NaN NaN]; ok=false; agree=NaN; W=size(I,2);
if isequal(ref,I), shift=[0 0]; ok=true; agree=0; return; end
if W<64||size(I,1)<32, return; end
ranges={1:floor(W/2),floor(W/2)+1:W}; d=nan(2,2); corr=nan(2,1);
for k=1:2
 x=ranges{k}; [d(k,:),corr(k)]=one(ref(:,x),I(:,x),c.motion_max_px);
end
agree=norm(d(1,:)-d(2,:));
ok=all(isfinite(d(:)))&&all(corr>=c.motion_min_corr)&&agree<=c.motion_agreement_px&&all(abs(d(:))<=c.motion_max_px);
if ok, shift=mean(d,1); end
end
function [d,q]=one(ref,I,maxshift)
a=double(ref); b=double(I); [H,W]=size(a);
% Gradient-like high-pass suppression of illumination/background; tapered edges.
a=a-imfilter(a,fspecial('gaussian',[9 9],2),'replicate');
b=b-imfilter(b,fspecial('gaussian',[9 9],2),'replicate');
wy=.5-.5*cos(2*pi*(0:H-1)'/max(1,H-1)); wx=.5-.5*cos(2*pi*(0:W-1)/max(1,W-1));
a=a.*(wy*wx); b=b.*(wy*wx);
den=norm(a(:))*norm(b(:)); d=[NaN NaN]; q=NaN; if den<=eps, return; end
cc=real(ifft2(fft2(b).*conj(fft2(a))))/den; cc=fftshift(cc);
cy=floor(H/2)+1; cx=floor(W/2)+1; m=ceil(maxshift)+1;
tile=cc(cy-m:cy+m,cx-m:cx+m); [q,k]=max(tile(:)); [y,x]=ind2sub(size(tile),k);
iy=cy-m+y-1; ix=cx-m+x-1;
if abs(ix-cx)>maxshift||abs(iy-cy)>maxshift, return; end
dx=parab(cc(iy,ix-1),cc(iy,ix),cc(iy,ix+1)); dy=parab(cc(iy-1,ix),cc(iy,ix),cc(iy+1,ix));
d=[ix-cx+dx,iy-cy+dy];
end
function p=parab(a,b,c)
d=a-2*b+c; p=0; if d<-eps, p=max(-.5,min(.5,.5*(a-c)/d)); end
end
