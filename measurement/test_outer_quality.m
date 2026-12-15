function test_outer_quality()
c=cfg_raw_measurement();
[X,Y]=meshgrid(1:240); u=120.3; v=119.7; r=50; B=hypot(X-u,Y-v)<=r;
[a,ok]=fit_mask_center(B,u,v,r,c,'outer'); assert(ok&&norm(a-[u v])<.2);
cut=90; [~,ok]=fit_mask_center(B(:,cut:end),u-cut+1,v,r,c,'outer'); assert(~ok);
D=hypot(X-u,Y-v); B=(D<=r&D>=r-5)|D<=32;
[~,ok]=fit_mask_center(B(:,cut:end),u-cut+1,v,r,c,'outer'); assert(~ok);
I=uint16(20000+15000*exp(-((X-80).^2+(Y-90).^2)/100)+13000*exp(-((X-170).^2+(Y-145).^2)/110));
[d,ok]=estimate_same_z_motion(I,circshift(I,[1 -1]),c.center_quality); assert(ok&&norm(d-[-1 1])<.2);
disp('Complete Outer quality core tests passed');
end
