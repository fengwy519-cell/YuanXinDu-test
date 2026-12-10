function test_center_algorithms()
c=cfg_measurement(); [X,Y]=meshgrid(1:320,1:320); r=500/c.pixel_um;
for z=c.z_mm
 u=160.2+z*.2/c.pixel_um; v=160.4-z*.1/c.pixel_um;
 I=uint16(45000-30000*.5.*erfc((hypot(X-u,Y-v)-r)/(sqrt(2)*(1+abs(z)*2))));
 [p,ok,why]=fit_outer_circle(I,160.2,160.4,r,c); assert(ok,why); assert(norm(p-[u v])<.08);
 [p,ok,why]=fit_binary_centroid(I,160.2,160.4,r,22,c); assert(ok,why); assert(norm(p-[u v])<.15);
 [p,ok,why]=fit_gray_centroid(I,160.2,160.4,r,22,c); assert(ok,why); assert(norm(p-[u v])<.05);
end
disp('Synthetic center algorithm smoke test passed');
end
