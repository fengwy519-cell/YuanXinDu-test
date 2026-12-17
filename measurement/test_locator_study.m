function test_locator_study()
% Isolated subpixel shift, uneven brightness and unavailable global crossing.
[x,y]=meshgrid(-100:100); r=hypot(x-.35,y+.25);
I=uint16(1000+(20000+3000*y./max(1,r)).*.5.*(1+erf((r-50)/sqrt(8))));
[c,d,reason]=locator_frame(I,[101 101],50,11000);
assert(reason=="通过"&&d(5)==72);
assert(all(hypot(c(:,1)-101.35,c(:,2)-100.75)<.14));
[c,~,reason]=locator_frame(I,[101 101],50,40000);
assert(reason=="全局交点不足"&&isnan(c(1,1))&&isfinite(c(2,1)));
c=locator_frame(zeros(size(I),'uint16'),[101 101],50,10000);
assert(all(isnan(c(:))));
% Synthetic tilted plane with repeated Z stacks.
fov=ones(6,1); id=(1:6)'; obs=id; type=repmat("A1",6,1);
x=[-1;0;1;-1;0;1]; y=[1;1;1;-1;-1;-1]; ok=true(6,1);
r0.overlap_observations=table(obs,fov,id,type,x,y,ok);
[ip,iz]=ndgrid(1:6,-2:.5:2); id=ip(:); z=iz(:); fov=ones(size(z)); fit_used=true(size(z)); n=fov;
q.zstats=table(fov,id,z,fit_used,n); q.refine_config.min_frames=1;
A=q.zstats; A.stat_keep=fit_used; A.frame=fov;
A.u=.01*id.*z.^2; A.v=-A.u;
for mode=["strict","half","gradient","esf"]
 A.(mode+"_u")=A.u; A.(mode+"_v")=A.v;
end
A.right=id; A.left=-id; A.top=id; A.bottom=-id;
A.wr=2+(z-.1*x(id)+.05*y(id)).^2; A.wl=A.wr; A.wb=A.wr; A.wt=A.wr;
[P,~,H]=locator_diagnostics(A,q,r0);
assert(max(abs(P.cv+.01*obs))<1e-10&&H.rms_mm(1)<1e-9&&abs(H.x_mrad(1)-1000*atan(.1))<1e-8);
disp('test_locator_study PASS');
end
