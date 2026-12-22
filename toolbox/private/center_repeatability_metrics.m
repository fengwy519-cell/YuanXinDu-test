function q=center_repeatability_metrics(U,E,mask,motion,minframes,minz)
% U: Z x frame x 2, E: radial circle RMS on the same frames.
% No threshold perturbation, composite score or cross-Z regression.
nz=size(U,1); nf=size(U,2);
mask=mask&all(isfinite(U),3)&all(isfinite(motion),3)&isfinite(E);
use=sum(mask,2)>=minframes;
q=struct('valid',false,'nz',nnz(use),'coverage',mean(mask(:)),'sd_raw',NaN,'sd',NaN,'rms90',NaN);
if q.nz<minz, return; end
s=[]; sr=[];
for iz=find(use)'
 g=mask(iz,:); a=reshape(U(iz,:,:),nf,2); a=a(g,:);
 b=reshape(motion(iz,:,:),nf,2); b=b(g,:);
 sr(end+1)=sum(var(a,0,1)); s(end+1)=sum(var(a-b,0,1));
end
q.sd_raw=sqrt(mean(sr)); q.sd=sqrt(mean(s));
mask=mask&use; q.rms90=quality_p90(E(mask));
q.valid=all(isfinite([q.sd_raw q.sd q.rms90]));
end
