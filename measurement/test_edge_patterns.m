function test_edge_patterns()
% Full disk near edge, clipped disk, and full disk with clipped background.
c=cfg_measurement(); r=500/c.pixel_um;
[X,Y]=meshgrid(1:420,1:420);
I=uint16(45000-30000*(hypot(X-85,Y-110)<=r | hypot(X-35,Y-310)<=r | hypot(X-280,Y-210)<=r));
P=detect_patterns(I,c);
assert(any(hypot(P.u-85,P.v-110)<3),'Complete edge disk should be detected');
assert(~any(P.v>260 & P.u<120),'Clipped disk must not be detected');
[~,ok,why]=fit_gray_centroid(I,85,110,r,22,c);
assert(~ok && strcmp(why,'integration_aperture_boundary'));
J=uint16(45000-30000*(hypot(X-101,Y-210)<=r));
[uv,ok,why]=fit_gray_centroid(J,101,210,r,22,c);
assert(ok,why); assert(norm(uv-[101 210])<0.02);
disp('Edge pattern tests passed');
end
