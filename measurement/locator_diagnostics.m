function [P,C,H,L]=locator_diagnostics(A,q,r)
% Compare all methods on one common set, without conditioning on single-FOV pass.
P=r.overlap_observations(:,{'obs','fov','id','type','x','y','ok'});
Z=q.zstats; [ok,j]=ismember([A.fov A.id A.z],[Z.fov Z.id Z.z],'rows'); assert(all(ok));
L=Z(:,{'fov','id','z','fit_used','n'}); L.strict=zeros(height(Z),1); L.common=L.strict;
L.width_px=nan(height(Z),1); L.lost_frames=strings(height(Z),1);
M=nan(height(Z),8); V=nan(height(Z),4);
xy=[A.u A.v A.half_u A.half_v A.gradient_u A.gradient_v A.esf_u A.esf_v];
for k=1:height(Z)
 ix=j==k&A.stat_keep; strict=ix&isfinite(A.strict_u);
 L.strict(k)=nnz(strict); if any(ix&~strict), L.lost_frames(k)=strjoin(string(A.frame(ix&~strict))',','); end
 use=ix&all(isfinite(xy),2); L.common(k)=nnz(use);
 if L.common(k)>=q.refine_config.min_frames
  M(k,:)=mean(xy(use,:),1);
  V(k,:)=median([A.right(use)-A.left(use) A.bottom(use)-A.top(use) ...
   (A.wr(use)+A.wl(use))/2 (A.wb(use)+A.wt(use))/2],1,'omitnan');
 end
 wd=median([A.wr(ix) A.wb(ix) A.wl(ix) A.wt(ix)],2,'omitnan');
 if nnz(isfinite(wd))>=q.refine_config.min_frames, L.width_px(k)=median(wd,'omitnan'); end
end
L=[L array2table(V,'VariableNames',{'du_dn','dv_dn','wu_px','wv_px'})];
names={'n','cu','cv','half_cu','half_cv','gradient_cu','gradient_cv','esf_cu','esf_cv', ...
 'du_dn','dv_dn','wu_px','wv_px','focus_mm'};
D=nan(height(P),numel(names));
for i=1:height(P)
 k=find(Z.fov==P.fov(i)&Z.id==P.id(i)); [z,ord]=sort(Z.z(k)); k=k(ord);
 good=isfinite(M(k,1)); D(i,1)=nnz(good);
 if nnz(good)>=5
  t=z(good); B=[ones(size(t)) t t.^2]\M(k(good),:);
  D(i,2:9)=B(3,:); D(i,10:13)=median(V(k(good),:),1,'omitnan');
 end
 D(i,14)=locator_focus(z,L.width_px(k));
end
P=[P array2table(D,'VariableNames',names)];
C=table();
for typ=["全部" "A1" "A2"]
 for axis=["u" "v"]
  d=P.("d"+axis+"_dn"); a=P.("c"+axis); h=P.("half_c"+axis);
  g=P.("gradient_c"+axis); e=P.("esf_c"+axis); w=P.("w"+axis+"_px");
  k=(typ=="全部"|string(P.type)==typ)&all(isfinite([a h g e d w]),2);
  if nnz(k)<3, continue; end
  R=corrcoef([d(k) a(k) h(k) g(k) e(k) w(k) a(k)-h(k)]);
  C=[C;table(typ,axis,nnz(k),median(a(k)),median(h(k)),median(g(k)),median(e(k)), ...
   R(1,2),R(1,3),R(1,4),R(1,5),R(6,7),'VariableNames', ...
   {'type','axis','n','base','half','gradient','esf','r_base','r_half','r_gradient','r_esf','r_width_shift'})];
 end
end
H=table(); P.focus_resid_mm=nan(height(P),1);
for f=[0 unique(P.fov)']
 k=isfinite(P.focus_mm)&(f==0|P.fov==f);
 X=[ones(nnz(k),1) P.x(k) P.y(k)];
 if nnz(k)<4||rank(X)<3, continue; end
 b=X\P.focus_mm(k); res=P.focus_mm(k)-X*b;
 H=[H;table(f,nnz(k),b(1),1000*atan(b(2)),1000*atan(b(3)),sqrt(mean(res.^2)), ...
  max(res)-min(res),'VariableNames',{'fov','n','z0_mm','x_mrad','y_mrad','rms_mm','pv_mm'})];
 if f==0, P.focus_resid_mm(k)=res; end
end
end
