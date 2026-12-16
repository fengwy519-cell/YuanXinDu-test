function test_center_common_motion()
% Synthetic 11 x 20 legacy study. Old registration accepts just 30/220 frames.
np=5; nz=11; nf=20;
t=reshape((1:nf)-10.5,1,1,nf,1,1);
u=reshape(1:np,np,1)+reshape(1:nz,1,nz)+t+reshape([0 8],1,1,1,2);
U=cat(5,u,-u); g=true(np,nz,nf);
U(1,2,3,:,1)=U(1,2,3,:,1)+10;
[m,n,used]=center_common_motion(U,g,16);
assert(all(used)&&all(n(:)==5));
assert(isequal(m(:,:,1,1),repmat(reshape(t,1,nf),nz,1)));
assert(isequal(m(:,:,2,2),-m(:,:,1,1)));
r.config=cfg_raw_measurement(); r.config.nframe=nf; r.config.x_mm=0;
r.reference=table((1:np)',repmat("A",np,1),ones(np,1),ones(np,1), ...
 'VariableNames',{'id','type','u','v'});
r.centers=U; r.center_shift=m; r.ok=cat(4,g,g); r.circle_rms=ones(size(r.ok));
r.thresholds=ones(nz,nf,2); r.variants=table(["otsu";"isodata"],'VariableNames',{'threshold_method'});
r.motion_ok=false(nz,nf); r.motion_ok(:,10)=true; r.motion_ok(6,:)=true;
r.motion=nan(nz,nf,2);
P=evaluate_selected_field_quality({r},1,r.config);
assert(all(P.valid & P.valid_z==11 & P.eligible_frames==220 & P.lost_motion_frames==0));
assert(P.repeat_SD_px(1)>0 && P.repeat_SD_px(2)==0 && P.raw_SD_px(2)>0);
g(1:2,3,1)=false;
[m,~,used]=center_common_motion(U,g,16);
assert(~used(3)&&all(used([1 2 4:end]))&&all(reshape(m(3,:,:,:),[],1)==0));
disp('test_center_common_motion passed');
end
