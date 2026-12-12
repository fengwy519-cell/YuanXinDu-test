function test_refine_measurement()
c=cfg_refine_measurement(); c.min_frames=8;
uv=zeros(10,2); uv(5,:)=[.6 -.5]; [keep,flag,ok]=refine_frame_group(uv,true(10,1),c);
assert(ok&&nnz(keep)==9&&flag(5));
z=(-2:.5:2)'; m=[.3*z,-.1*z]; m(5,1)=m(5,1)+.8;
r=refine_z_fit(z,m,true(9,1),c,6.5,eye(2)); assert(r.flag(5)&&~r.used(5)&&max(r.after.rms)<1e-10);
c=cfg_raw_measurement(); [X,Y]=meshgrid(1:200); B=hypot(X-100,Y-100)<40; I=uint16(50000-35000*double(B));
[M,t]=binarize_raw_frame(I,c); assert(M(100,100)&&~M(1,1)&&isfinite(t));
disp('Raw preprocessing and QC smoke tests passed');
end
