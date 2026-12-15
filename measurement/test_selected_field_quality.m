function test_selected_field_quality()
c=cfg_raw_measurement(); nz=9; nf=10; np=2; nv=2;
r.config=c; r.config.x_mm=0; r.config.z_mm=-2:.5:2; r.config.nframe=nf;
r.reference=table([1;2],[100;200],[100;100],["A1";"A2"],'VariableNames',{'id','u','v','type'});
r.centers=zeros(np,nz,nf,nv,2); r.circle_rms=.3*ones(np,nz,nf,nv);
r.ok=true(np,nz,nf,nv); r.arc=360*ones(np,nz,nf,nv);
r.variants=table(["otsu";"otsu"],[0;500],'VariableNames',{'threshold_method','delta_DN'});
r.thresholds=20000*ones(nz,nf,nv); r.motion=zeros(nz,nf,2); r.motion_ok=true(nz,nf);
r.ok(1,1:3,:,2)=false; r.arc(2,1:3,:,1)=270;
[P,F,S]=evaluate_selected_field_quality({r},1,c);
assert(P.valid(1)&&P.valid_z(1)==9&&~P.valid(2)&&P.reason(2)=="recognition_insufficient");
assert(F.n_valid==1&&S.n_valid==1);
r=rmfield(r,'arc'); r.ok(2,1:3,:,1)=false;
[P,F,S]=evaluate_selected_field_quality({r},1,c);
assert(P.valid(1)&&~P.valid(2)&&F.n_valid==1&&S.n_valid==1);
r.motion_ok(1:3,:)=false;
[P,~,~]=evaluate_selected_field_quality({r},1,c);
assert(~any(P.valid)&&P.reason(1)=="motion_invalid");
disp('Selected field quality tests passed');
end
