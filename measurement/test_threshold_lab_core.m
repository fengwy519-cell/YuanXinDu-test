function test_threshold_lab_core()
c=cfg_raw_measurement(); assert(c.denoise_median_size==1&&~c.export_denoised_stack);
[X,Y]=meshgrid(1:200); r=hypot(X-100.3,Y-99.7);
I=uint16(10000+40000*min(1,max(0,(r-35)/10)));
[B,t,J]=binarize_raw_frame(I,c); assert(isequal(I,J)&&B(100,100)&&~B(1,1));
c.threshold_offset_dn=1000; [B2,t2]=binarize_raw_frame(I,c); assert(t2>t&&nnz(B2)>=nnz(B));
c.threshold_method='fixed'; c.threshold_fixed_dn=25000; [B3,t3]=binarize_raw_frame(I,c); assert(t3==25000&&isequal(B3,I<=25000));
[uv,ok]=fit_mask_center(B3,100.3,99.7,39,c,'outer'); assert(ok&&norm(uv-[100.3 99.7])<.2);
disp('Threshold core tests passed');
end
