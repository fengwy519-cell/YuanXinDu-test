function R=locator_focus_repeat(A,q,r,models,P)
% Leave one frame index out across all layers, varying only sharpness estimates.
% Descriptive repeatability of focus estimation conditional on fixed trajectories.
nf=q.config.nframe; R=table(); if nf<3, return; end
W=median([A.wr A.wb A.wl A.wt],2,'omitnan'); W(~A.stat_keep)=NaN;
z=sort(q.config.z_mm(:)); [~,j]=ismember(A.z,z);
ix=sub2ind([numel(z) nf height(P)],j,A.frame,A.obs);
V=nan(numel(z),nf,height(P)); V(ix)=W;
planes=nan(height(P),nf);
for k=1:nf
 a=V(:,(1:nf)~=k,:); m=median(a,2,'omitnan');
 m(sum(isfinite(a),2)<max(2,q.refine_config.min_frames-1))=NaN;
 for i=1:height(P)
  planes(i,k)=locator_focus(z,m(:,1,i));
 end
end
for method=["original","half","gradient","esf"]
 if method=="original"
  b=r; Z=q.zstats;
 else
  a=models.(method);
  if ~isfield(a,'fusion')||~a.fusion.summary.ready, continue; end
  b=a.fusion; Z=a.zstats;
 end
 T=b.overlap_observations; M=b.report.sensitivity;
 [base,aux]=uncertainty_refit(b,q,Z,M.usable,false,P.focus_mm);
 if ~base.valid, continue; end
 ids=unique([b.report.points.obs;M.obs_a(M.usable);M.obs_b(M.usable)]);
 slopes=zeros(height(T),2); curvature=slopes;
 valid=true;
 for i=ids'
  t=Z(Z.fov==T.fov(i)&Z.id==T.id(i)&Z.fit_used,:);
  B=[ones(height(t),1) t.z t.z.^2]\[t.u t.v];
  slopes(i,:)=B(2,:); curvature(i,:)=B(3,:);
  planes_i=planes(i,:);
  inside=planes_i>=min(t.z)&planes_i<=max(t.z);
  if ~all(inside), valid=false; break; end
 end
 draws=nan(nf,1);
 if valid
  for k=1:nf
   p=zeros(height(T),1); p(ids)=planes(ids,k);
   A0=1000*atan(q.config.pixel_um/1000*(slopes+2*p.*curvature)*q.config.R');
   xy=aux.L*A0;
   t=calc_relative_theta(table(xy(:,1),xy(:,2),'VariableNames',{'tx','ty'}));
   draws(k)=t.xy;
  end
 end
 u=(nf-1)/sqrt(nf)*std(draws);
 R=[R;table(method,base.T_mrad,u,max(abs(draws-base.T_mrad)), ...
  'VariableNames',{'method','T_focus_mrad','u_focus_jackknife_mrad','max_shift_mrad'})];
end
end
