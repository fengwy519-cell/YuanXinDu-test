function test_selected_field_quality()
c=cfg_raw_measurement(); nz=9; nf=10; np=2; nv=2;
r.config=c; r.config.x_mm=0; r.config.z_mm=-2:.5:2; r.config.nframe=nf;
r.reference=table([1;2],[100;200],[100;100],["A1";"A2"],'VariableNames',{'id','u','v','type'});
r.centers=zeros(np,nz,nf,nv,2); r.circle_rms=.3*ones(np,nz,nf,nv);
r.ok=true(np,nz,nf,nv); r.arc=360*ones(np,nz,nf,nv);
r.thresholds=20000*ones(nz,nf,nv); r.motion=zeros(nz,nf,2); r.motion_ok=true(nz,nf);
% Selected setting succeeds; other candidate loses three Z.
r.ok(1,1:3,:,2)=false;
% Second selected Pattern needs partial frames to reach the min Z requirement.
r.arc(2,1:3,:,1)=270;
[P,F,S]=evaluate_selected_field_quality({r},1,c,false);
assert(P.valid(1)&&P.valid_z(1)==9&&~P.valid(2)&&P.reason(2)=="partial_disabled");
assert(F.n_valid==1&&S.n_valid==1&&S.used_partial_frames==0);
[P,F,S]=evaluate_selected_field_quality({r},1,c,true);
assert(all(P.valid)&&all(P.valid_z==9)&&F.n_valid==2&&S.used_partial_frames==30);
assert(abs(P.circle_RMS90_px(2)-.3)<1e-12);
% Motion QC is independent of other threshold candidates.
r.motion_ok(1:3,:)=false;
[P,~,~]=evaluate_selected_field_quality({r},1,c,true);
assert(~any(P.valid)&&all(P.reason=="motion_invalid"));
disp('Selected field quality tests passed');
end
