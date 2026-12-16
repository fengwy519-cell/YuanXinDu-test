function test_review_pattern_frame()
file=[tempname '.tif']; guard=onCleanup(@()delete(file));
c=cfg_raw_measurement(); c.z_mm=[-.5 0]; c.nframe=2; c.denoise_median_size=3;
c.threshold_method='otsu'; c.threshold_offset_dn=0;
[x,y]=meshgrid(1:256);
for j=1:4
 I=uint16(54000*ones(size(x))); I(hypot(x-127-j,y-128)<=25)=1200;
 I(128,128)=65000;
 imwrite(I,file,'WriteMode','append','Compression','none');
end
q.config=c;
q.coverage=table(1,256,256,'VariableNames',{'fov','width_px','height_px'});
t=table(1,1,128,128,25,'VariableNames',{'fov','id','u_ref','v_ref','radius_px'});
[B,dn]=binarize_raw_frame(I,c);
[uv,ok,~,~,rms]=fit_mask_center(B,128,128,25,c,'outer'); assert(ok);
q.frames=table(1,1,0,2,uv(1),uv(2),ok,rms,true,'VariableNames', ...
 {'fov','id','z','frame','u','v','ok','circle_rms_px','stat_keep'});
q.zstats=table(1,1,0,true,'VariableNames',{'fov','id','z','fit_used'});
v=review_pattern_frame(q,t,2,2,file);
assert(v.page==4&&v.fit&&v.kept&&v.ok&&v.threshold==dn);
assert(isequal(v.raw,I(v.y,v.x))&&isequal(v.mask,B(v.y,v.x)));
assert(v.raw(v.y==128,v.x==128)==65000&&v.mask(v.y==128,v.x==128));
q.frames.u=0; caught=false;
try, review_pattern_frame(q,t,2,2,file); catch err, caught=contains(err.message,'残差'); end
assert(caught);
end
