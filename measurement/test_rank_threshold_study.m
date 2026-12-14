function test_rank_threshold_study()
% Known slopes, stable middle triplet, unstable alternative center estimator.
root=tempname; mkdir(root); guard=onCleanup(@()rmdir(root,'s'));
c=cfg_raw_measurement(); c.z_mm=-2:.5:2; c.nframe=10; c.export_excel=false;
z=c.z_mm(:); nz=numel(z); nf=c.nframe;
r.config=c; r.output=root; r.reference=table(1,"A2",'VariableNames',{'id','type'});
r.variants=table(repmat("isodata",5,1),(-1000:500:1000)','VariableNames',{'threshold_method','delta_DN'});
r.centers=zeros(1,nz,nf,5,2,2); r.ok=true(1,nz,nf,5,2); r.thresholds=zeros(nz,nf,5);
slope=[.3 .01 0 .01 .3];
for j=1:5
 r.thresholds(:,:,j)=20000+r.variants.delta_DN(j);
 for m=1:2
  r.centers(1,:,:,j,m,1)=reshape(repmat((.2+slope(j)*m)*z,1,nf),1,nz,nf,1,1,1);
 end
end
a=rank_threshold_study(r);
assert(~isempty(a.recommended_cfg)&&a.best_candidate.delta_DN==0&&a.best_candidate.center_method=="outer");
assert(a.best_candidate.qualified);
disp('Threshold ranking synthetic test passed');
end
