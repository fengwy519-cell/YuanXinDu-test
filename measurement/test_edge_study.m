function test_edge_study()
% Known centred dark circle with vertical contrast variation, then a clipped ROI.
[x,y]=meshgrid(-100:100); r=hypot(x,y);
I=uint16(1000+(20000+4000*y./max(r,1))./(1+exp(-(r-50)/2)));
[v,p]=edge_profile(I,[101 101],50,11000);
assert(v(1)==72&&abs(v(3))>.5&&norm(v(4:5))<.04&&all(isfinite(p(:))));
v=edge_profile(zeros(size(I),'uint16'),[101 101],50,11000);
assert(isnan(v(4)));
v=edge_profile(I(:,100:end),[2 101],50,11000); assert(isnan(v(4)));
z=(-2:.5:2.5)'; y=[2*z+.12*z.^2 1-.118*z.^2];
[d,w,h,e]=edge_derivative(z,y,0);
assert(norm(d-[2 0])<1e-10&&max(h)<1&&norm(e)<1e-10&&abs(sum(w))<1e-10);
assert(norm(edge_derivative(z,y,.5)-[2.12 -.118])<1e-10);
v=trajectory_fit(z,y,6.5); assert(abs(v(9)+.3835)<1e-6);
% Off-grid focus and absent focus.
q.config.R=eye(2); q.config.pixel_um=6.5; q.refine_config.min_frames=8;
n=numel(z); fov=ones(n,1); id=fov; u=y(:,1); v=y(:,2); fit_used=true(n,1);
q.zstats=table(fov,id,z,u,v,fit_used); q.zstats.n=10*fov;
L=table(2+(z-.18).^2,'VariableNames',{'width_px'});
for key={'global_du','global_dv','local_du','local_dv','bottom_dn','top_dn','bottom_width','top_width'}
 L.(key{1})=zeros(n,1);
end
P=table(1,1,'VariableNames',{'fov','id'}); A=edge_points(P,q,L);
assert(abs(A.focus_mm-.18)<1e-10&&A.local_shift_mrad==0);
L.width_px=4+z; A=edge_points(P,q,L); assert(isnan(A.focus_mm));
disp('test_edge_study PASS');
end
