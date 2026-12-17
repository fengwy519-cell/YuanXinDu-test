function u=review_uncertainty_data(r,d)
% Match the *actual* representative by observation ID. Never borrow a peer's U.
R=r.report; P=R.points; S=R.summary;
a=r.overlap_observations;
i=find(a.fov==d.P.fov&a.id==d.P.id);
assert(isscalar(i),'图案与融合记录不对应');
u.obs=a.obs(i); k=P.obs==u.obs;
u.representative=any(k);
u.bias=any(R.sensitivity.usable & (R.sensitivity.obs_a==u.obs|R.sensitivity.obs_b==u.obs));
u.axes=[d.u_frame;d.u_residual;nan(3,2)];
if u.representative
 u.axes(3,:)=[P.u_x_mrad(k) P.u_y_mrad(k)];
 u.axes(4,:)=[P.u_rel_x_mrad(k) P.u_rel_y_mrad(k)];
 u.axes(5,:)=2*u.axes(4,:);
end
u.relative_pct=NaN;
if S.relative_xy_mrad>0, u.relative_pct=100*S.U_cond_k2_mrad/S.relative_xy_mrad; end
u.n=numel(R.draws_mrad); u.pixel=r.acquisition.pixel_um;
u.check=std(R.draws_mrad(:),0);
u.delta=[diff(R.worst.tx) diff(R.worst.ty)];
u.norm=norm(u.delta)/2;
assert(u.n>1 && abs(u.check-S.u_cond_mrad)<=1e-10 && abs(2*u.check-S.U_cond_k2_mrad)<=1e-10 && ...
 abs(u.norm-S.relative_xy_mrad)<=1e-8,'模拟样本、最大差点对与测量汇总不一致，请核对 fusion.mat');
% Reconstruct the two single-FOV comparison estimates from the exact support.
a=d.Z(d.Z.fit_used,:); u.fit=a; u.ss=sum((a.z-mean(a.z)).^2);
u.calculated=nan(2,2); u.inputs=nan(height(a),8);
if height(a)<3||u.ss<=0, return; end
Rxy=r.acquisition.R;
dz=a.z-mean(a.z); w=dz/u.ss;
se=[a.sd_u a.sd_v]./sqrt(a.n);
e=[a.resid_u_after a.resid_v_after]*Rxy';
u.calculated(1,:)=u.pixel*sqrt(sum((w.*se).^2,1)*(Rxy.^2)');
u.calculated(2,:)=u.pixel*sqrt(sum(e.^2,1)/(height(a)-2)/u.ss);
assert(all(abs(u.calculated-u.axes(1:2,:))<=1e-8,'all'),'单场输入与不确定度不一致，请核对 results.mat');
u.inputs=[a.z a.n w se e 1/height(a)+dz.^2/u.ss];
end
