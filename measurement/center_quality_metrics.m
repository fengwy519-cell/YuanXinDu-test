function q=center_quality_metrics(U,mask,motion,minframes,minz)
% U = Z x frame x 3 x 2. Same-page threshold sensitivity; no Z regression.
nz=size(U,1); nf=size(U,2);
q=struct('valid',false,'nz',0,'coverage',mean(mask(:)),'sd_raw',NaN,'sd',NaN,'dt',NaN,'cqi',NaN);
mask=mask&all(isfinite(motion),3);
for k=1:3, mask=mask&all(isfinite(reshape(U(:,:,k,:),nz,nf,2)),3); end
n=sum(mask,2); use=n>=minframes; q.nz=nnz(use);
if q.nz<minz, return; end
s=[]; sr=[]; d=[];
for iz=find(use)'
 g=mask(iz,:); a=reshape(U(iz,:,2,:),nf,2); a=a(g,:);
 b=reshape(motion(iz,:,:),nf,2); b=b(g,:);
 sr(end+1)=sum(var(a,0,1)); s(end+1)=sum(var(a-b,0,1));
 lo=reshape(U(iz,:,1,:),nf,2); hi=reshape(U(iz,:,3,:),nf,2);
 dl=lo(g,:)-a; dh=hi(g,:)-a;
 d=[d;max(hypot(dl(:,1),dl(:,2)),hypot(dh(:,1),dh(:,2)))];
end
q.sd_raw=sqrt(mean(sr)); q.sd=sqrt(mean(s)); q.dt=quality_p90(d);
q.cqi=hypot(q.sd,q.dt/sqrt(3)); q.valid=isfinite(q.cqi);
end
