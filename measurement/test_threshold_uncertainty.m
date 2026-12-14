function test_threshold_uncertainty()
c=cfg_raw_measurement(); z=(-2:.5:2)'; n=numel(z); nf=10;
opt=struct('min_frames',8,'min_z',7,'min_common_fraction',.75);
Q=zeros(n,nf,3,2); good=true(n,nf,3);
for k=1:3
 Q(:,:,k,1)=repmat((.2+(k-2)*.01)*z,1,nf);
end
q=estimate_threshold_uncertainty(z,Q,good,c,opt);
expected=max(abs(1000*atan(c.pixel_um/1000*[.19 .21])-1000*atan(c.pixel_um/1000*.2)))/sqrt(3);
assert(q.valid&&abs(q.u_threshold(1)-expected)<1e-10&&abs(q.U_proxy-2*expected)<1e-10);
% Identical per-Z repeat noise, no mean residual: propagated repeat floor.
Q=zeros(n,nf,3,2); e=linspace(-.05,.05,nf);
for k=1:3, Q(:,:,k,1)=repmat(.2*z,1,nf)+repmat(e,n,1); end
q=estimate_threshold_uncertainty(z,Q,good,c,opt);
g=c.pixel_um/(1+(c.pixel_um/1000*.2)^2);
assert(q.valid&&abs(q.u_repeat(1)-g*std(e)/sqrt(nf*sum(z.^2)))<1e-10&&q.u_extra(1)<1e-10);
good(1:3,:,:)=false; q=estimate_threshold_uncertainty(z,Q,good,c,opt); assert(~q.valid);
disp('Uncertainty component tests passed');
end
