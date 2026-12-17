function P=edge_points(P,q,L)
% Compare original, global grey crossing and local half-height on the same Z.
Z=q.zstats; g=q.config;
names={'focus_mm','common_z','base_cx','base_cy','global_cx','global_cy','local_cx','local_cy', ...
 'global_shift_mrad','local_shift_mrad','zero_shift_mrad','focus_shift_mrad','dn_bottom_top','width_bottom_top'};
A=nan(height(P),numel(names));
for i=1:height(P)
 k=find(Z.fov==P.fov(i)&Z.id==P.id(i)&Z.n>=q.refine_config.min_frames);
 [z,j]=sort(Z.z(k)); k=k(j);
 if numel(z)<5, continue; end
 xy=[Z.u(k) Z.v(k)]*g.R';
 if ~isempty(L)
  good=isfinite(L.local_du(k)); a=k(good); u=z(good); b=xy(good,:);
  A(i,2)=numel(a);
  if numel(a)>=5
   w=L.width_px(a); [~,m]=min(w);
   if m>1&&m<numel(a)&&w(m)<min(w([m-1 m+1]))&&max(w)>1.05*w(m)
    ix=m-1:m+1; p=polyfit(u(ix)-u(m),w(ix),2);
    peak=u(m)-p(2)/(2*p(1));
    if p(1)>0&&peak>=u(m-1)&&peak<=u(m+1), A(i,1)=peak; end
   end
   base=trajectory_fit(u,b,g.pixel_um);
   glob=trajectory_fit(u,b+[L.global_du(a) L.global_dv(a)]*g.R',g.pixel_um);
   loc=trajectory_fit(u,b+[L.local_du(a) L.local_dv(a)]*g.R',g.pixel_um);
   A(i,3:10)=[base(6:7) glob(6:7) loc(6:7) norm(glob(8:9)-base(8:9)) norm(loc(8:9)-base(8:9))];
   A(i,13:14)=[median(L.bottom_dn(a)-L.top_dn(a),'omitnan') median(L.bottom_width(a)-L.top_width(a),'omitnan')];
  end
 end
 fit=Z.fit_used(k); t=z(fit); y=xy(fit,:);
 if numel(t)<5, continue; end
 v=trajectory_fit(t,y,g.pixel_um);
 for j=1:2
  planes=[0 A(i,1)]; ref=planes(j);
  if ref>=min(t)&&ref<=max(t)
   slope=edge_derivative(t,y,ref);
   A(i,10+j)=norm(1000*atan(g.pixel_um/1000*slope)-v(8:9));
  end
 end
end
P=[P array2table(A,'VariableNames',names)];
end
