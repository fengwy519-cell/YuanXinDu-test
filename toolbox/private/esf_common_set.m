function [out,D]=esf_common_set(r,q,esf,other,label)
% Paired control only. Intersect both final frame and layer masks, use one
% representative per physical group and common, originally usable links.
% Never search subsets for a smaller T. Keep failures in the exported rows.
T=r.overlap_observations; c=q.refine_config; g=q.config; Z=esf.zstats;
F=esf.frames; G=other.frames; W=other.zstats;
keys={'fov','id','z','frame'};
assert(isequal(F(:,keys),G(:,keys))&&isequal(Z(:,keys(1:3)),W(:,keys(1:3))), ...
 '帧号或层次序不一致');
[ok,iz]=ismember([F.fov F.id F.z],[Z.fov Z.id Z.z],'rows'); assert(all(ok));
keep=F.stat_keep&G.stat_keep&isfinite(F.u)&isfinite(F.v)&isfinite(G.u)&isfinite(G.v);
Z.n=accumarray(iz(keep),ones(nnz(keep),1),[height(Z) 1]);
Z.fit_used=Z.fit_used&W.fit_used&Z.n>=c.min_frames;
Y=Z;
for k=find(Z.fit_used)'
 a=keep & iz==k;
 v=[F.u(a) F.v(a) G.u(a) G.v(a)]; b=mean(v,1); sd=std(v,0,1);
 Z.u(k)=b(1); Z.v(k)=b(2); Y.u(k)=b(3); Y.v(k)=b(4);
 Z.sd_u(k)=sd(1); Z.sd_v(k)=sd(2); Y.sd_u(k)=sd(3); Y.sd_v(k)=sd(4);
end
D=T(:,{'obs','fov','id','type','group'}); D.control=repmat(label,height(D),1);
D.common_z=zeros(height(T),1); D.esf_ok=false(height(T),1); D.other_ok=D.esf_ok;
D.angle_change_mrad=nan(height(T),1);
for i=1:height(T)
 k=Z.fit_used & Z.fov==T.fov(i) & Z.id==T.id(i); D.common_z(i)=nnz(k);
 if nnz(k)<c.min_z, continue; end
 [D.esf_ok(i),u]=eligible(Z(k,:),c,g);
 [D.other_ok(i),v]=eligible(Y(k,:),c,g);
 D.angle_change_mrad(i)=norm(u-v);
end
good=T.ok & T.infield & D.esf_ok & D.other_ok;
% Keep ESF representative identity. An absent representative is never swapped.
P=r.report.points; P=P(good(P.obs),:); D.representative=ismember(T.obs,P.obs);
M=r.report.sensitivity; use=M.usable & good(M.obs_a) & good(M.obs_b);
for i=find(use)'
 a=T(M.obs_a(i),:); b=T(M.obs_b(i),:);
 za=Z.z(Z.fit_used & Z.fov==a.fov & Z.id==a.id);
 zb=Z.z(Z.fit_used & Z.fov==b.fov & Z.id==b.id);
 use(i)=numel(intersect(za,zb))>=c.min_z;
end
D.support=ismember(T.obs,[M.obs_a(use);M.obs_b(use)]);
out=table(label,height(P),nnz(use),false,NaN,NaN,NaN,"共同代表点不足","共同代表点不足", ...
 'VariableNames',{'control','points','links','valid','T_other','T_esf','delta_T','reason_other','reason_esf'});
if height(P)<2, return; end
r.report.points=P;
a=uncertainty_refit(r,q,Y,use,false); b=uncertainty_refit(r,q,Z,use,false);
out.reason_other=a.reason; out.reason_esf=b.reason;
if a.valid&&b.valid
 out.valid=true; out.T_other=a.T_mrad; out.T_esf=b.T_mrad; out.delta_T=b.T_mrad-a.T_mrad;
end
end

function [ok,theta]=eligible(z,c,g)
v=refine_z_fit(z.z,[z.u z.v],true(height(z),1),c,g.pixel_um,g.R);
a=v.before; theta=a.theta;
ok=all(isfinite(theta)) && max([z.sd_u;z.sd_v])<=c.max_frame_sd_px && ...
 all(a.rms<=c.max_resid_px)&&all(a.U_global<=c.max_residual_U_mrad);
end
