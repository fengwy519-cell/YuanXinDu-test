function g=complete_study_mask(r,j)
% New studies only contain complete circles. Exclude old noncomplete records.
np=height(r.reference); nz=numel(r.config.z_mm); nf=r.config.nframe;
u=reshape(r.centers(:,:,:,j,:),np,nz,nf,2);
e=reshape(r.circle_rms(:,:,:,j),np,nz,nf);
t=reshape(r.thresholds(:,:,j),1,nz,nf);
g=reshape(r.ok(:,:,:,j),np,nz,nf)&all(isfinite(u),4)&isfinite(e)&isfinite(t)&t>0&t<65535;
if isfield(r,'arc'), g=g&reshape(r.arc(:,:,:,j),np,nz,nf)==360; end
if r.variants.threshold_method(j)=="fixed"
 dn=r.config.threshold_fixed_dn+r.variants.delta_DN(j);
 if dn<=0||dn>=65535, g(:)=false; end
end
end
