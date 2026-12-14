function test_outer_quality()
c=cfg_raw_measurement(); c.partial_circle_enable=true;
[X,Y]=meshgrid(1:240); u=120.3; v=119.7; r=50; B=hypot(X-u,Y-v)<=r;
[a,ok,~,~,~,ar]=fit_mask_center(B,u,v,r,c,'outer'); assert(ok&&ar==360);
cut=90; [b,ok,why,~,~,ar]=fit_mask_center(B(:,cut:end),u-cut+1,v,r,c,'outer');
assert(ok&&strcmp(why,'partial_ok')&&ar>240&&norm(b+[cut-1 0]-a)<.2);
cut=101; [~,ok]=fit_mask_center(B(:,cut:end),u-cut+1,v,r,c,'outer'); assert(~ok);
n=9; nf=10; U=zeros(n,nf,3,2); m=zeros(n,nf,2);
for z=1:n
 for k=1:nf
  m(z,k,1)=.01*k;
  for j=1:3, U(z,k,j,1)=10*z+.01*k+.03*(j-2); end
 end
end
q=center_quality_metrics(U,true(n,nf),m,8,7);
assert(q.valid&&abs(q.sd)<1e-10&&abs(q.dt-.03)<1e-10&&abs(q.cqi-.03/sqrt(3))<1e-10);
% Verify translation sign and approximate magnitude on known integer shift.
I=uint16(20000+15000*exp(-((X-80).^2+(Y-90).^2)/100)+13000*exp(-((X-170).^2+(Y-145).^2)/110));
[d,ok]=estimate_same_z_motion(I,circshift(I,[1 -1]),c.center_quality); assert(ok&&norm(d-[-1 1])<.2);
disp('Outer quality core tests passed');
end
