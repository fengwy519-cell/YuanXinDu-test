function [F,C]=estimate_pattern_focus(folder,q)
% Fixed local ROI, native grayscale; normalized gradient energy per frame.
% Stage-coordinate focus estimate, no substitution of actual optical defocus.
c=q.config; F=table(); C=table();
for f=1:numel(c.x_mm)
 file=fullfile(folder,sprintf('X_%g.tif',c.x_mm(f))); info=imfinfo(file);
 P=q.detected{f}; nz=numel(c.z_mm); nf=c.nframe;
 scores=nan(height(P),nz,nf);
 for z=1:nz
  for k=1:nf
   I=imread(file,(z-1)*nf+k,'Info',info);
   for j=1:height(P)
    a=ceil(P.r(j)+3); x=max(1,round(P.u(j))-a):min(size(I,2),round(P.u(j))+a);
    y=max(1,round(P.v(j))-a):min(size(I,1),round(P.v(j))+a);
    [X,Y]=meshgrid(x-P.u(j),y-P.v(j)); ap=hypot(X,Y)<=P.r(j)+2;
    J=double(I(y,x)); vals=sort(J(ap)); N=numel(vals); if N<20, continue; end
    contrast=vals(max(1,ceil(.95*N)))-vals(max(1,ceil(.05*N)));
    if contrast<=0, continue; end
    % Explicit 5x5 kernel equals the intended sigma=0.7 Gaussian support.
    J=imfilter(J,fspecial('gaussian',[5 5],.7),'replicate'); [gx,gy]=gradient(J);
    scores(j,z,k)=mean(gx(ap).^2+gy(ap).^2)/contrast^2;
   end
  end
 end
 for j=1:height(P)
  m=reshape(median(scores(j,:,:),3,'omitnan'),[],1);
  z=c.z_mm(:); [zs,ix]=sort(z); m=m(ix);
  C=[C;table(repmat(f,nz,1),repmat(P.id(j),nz,1),zs,m,'VariableNames',{'fov','id','z','score'})];
  best=NaN; estimate=NaN; status="no_peak"; peak=NaN;
  good=find(isfinite(m));
  if ~isempty(good)
   [peak,i0]=max(m(good)); i=good(i0); best=zs(i); estimate=best;
   if i==1||i==nz, status="edge_peak";
   elseif all(isfinite(m(i-1:i+1)))&&m(i)>m(i-1)&&m(i)>m(i+1)
    t=zs(i-1:i+1)-zs(i); b=polyfit(t,m(i-1:i+1),2);
    if b(1)<0
     delta=-b(2)/(2*b(1));
     if delta>=t(1)&&delta<=t(3), estimate=best+delta; status="interior_peak"; else, status="sample_peak"; end
    else, status="sample_peak"; end
   else, status="sample_peak"; end
  end
  F=[F;table(f,P.id(j),best,estimate,peak,status,'VariableNames',{'fov','id','focus_sample_mm','focus_z_mm','peak_score','status'})];
 end
 fprintf('Focus: FOV %d/%d\n',f,numel(c.x_mm));
end
end
