function q=estimate_threshold_uncertainty(z,Q,good,c,opt)
% Q: Z x frame x [T-h,T,T+h] x [u,v]; good: Z x frame x 3.
% Random covariance approximation: independent frames and Z; OLS.
% Threshold component: assumed rectangular bound from local perturbations.
% U_proxy is twice the root-sum-square of directional standard components,
% NOT a calibrated 95% joint coverage region or complete uncertainty.
z=z(:); nz=numel(z); nf=size(Q,2);
q=struct('n_z',0,'coverage',0,'valid',false,'reason',"too_few_z", ...
 'center_sd_px',[NaN NaN],'center_u_px',[NaN NaN], ...
 'u_repeat',[NaN NaN],'u_fit',[NaN NaN],'u_extra',[NaN NaN], ...
 'u_threshold',[NaN NaN],'u_total',[NaN NaN],'theta',[NaN NaN], ...
 'U_proxy',NaN,'max_delta_mrad',NaN,'fit_rms_px',[NaN NaN]);
for k=1:3
 good(:,:,k)=good(:,:,k)&all(isfinite(reshape(Q(:,:,k,:),nz,nf,2)),3);
end
common=all(good,3); nn=sum(common,2); use=nn>=opt.min_frames;
q.n_z=nnz(use); q.coverage=mean(common(:));
if q.n_z<opt.min_z, return; end
if q.coverage<opt.min_common_fraction, q.reason="low_coverage"; return; end
n=q.n_z; a=z(use); dz=a-mean(a); Szz=sum(dz.^2);
if ~isfinite(Szz)||Szz<=0, q.reason="invalid_z"; return; end
A=[ones(n,1),dz]; w=dz/Szz; lev=1/n+dz.^2/Szz;
mu=nan(n,3,2); ss=nan(n,2); vm=ss; ss_sensor=ss; vm_sensor=ss;
ii=find(use);
for j=1:n
 iz=ii(j);
 for k=1:3
  b=reshape(Q(iz,:,k,:),nf,2); b=b(common(iz,:),:);
  g=b*c.R'; mu(j,k,:)=reshape(mean(g,1),1,1,2);
  if k==2
   ss(j,:)=std(g,0,1); vm(j,:)=ss(j,:).^2/nn(iz);
   ss_sensor(j,:)=std(b,0,1); vm_sensor(j,:)=ss_sensor(j,:).^2/nn(iz);
  end
 end
end
theta=nan(3,2); E=[];
for k=1:3
 y=reshape(mu(:,k,:),n,2); B=A\y; theta(k,:)=1000*atan(c.pixel_um/1000*B(2,:));
 if k==2, E=y-A*B; slope=B(2,:); end
end
% Exact arctan derivative with px/mm slope, output mrad.
g=c.pixel_um./(1+(c.pixel_um/1000*slope).^2);
var_repeat=sum(vm.*w.^2,1);
s2=sum(E.^2,1)/(n-2);
expected_residual=sum(vm.*(1-lev),1)/(n-2);
var_extra=max(0,s2-expected_residual)/Szz;
q.center_sd_px=sqrt(mean(ss_sensor.^2,1)); q.center_u_px=sqrt(mean(vm_sensor,1));
q.u_repeat=g.*sqrt(var_repeat); q.u_fit=g.*sqrt(s2/Szz); q.u_extra=g.*sqrt(var_extra);
delta=theta([1 3],:)-theta(2,:);
q.max_delta_mrad=max(hypot(delta(:,1),delta(:,2)));
q.u_threshold=max(abs(delta),[],1)/sqrt(3);
q.u_total=sqrt(q.u_repeat.^2+q.u_extra.^2+q.u_threshold.^2);
q.U_proxy=2*norm(q.u_total); q.theta=theta(2,:);
q.fit_rms_px=sqrt(mean((E*c.R).^2,1));
q.valid=isfinite(q.U_proxy); q.reason="ok"; if ~q.valid, q.reason="invalid"; end
end
