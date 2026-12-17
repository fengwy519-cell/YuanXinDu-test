function [row,aux]=uncertainty_refit(r,q,Z,use,trim,plane)
if nargin<6, plane=[]; end
aux=[];
% Fixed representatives and geometry. Refit only the supplied support.
% Z has the original observation keys. use indexes report.sensitivity.
T=r.overlap_observations; P=r.report.points; E=r.edges; M=r.report.sensitivity;
c=q.refine_config; g=q.config; p=g.pixel_um; R=g.R;
row=table(false,"",NaN,NaN,NaN,NaN,NaN,NaN,NaN,'VariableNames', ...
 {'valid','reason','T_mrad','obs_a','obs_b','min_z','min_pairs','max_shape_mrad','max_support_shift_mrad'});
assert(isequal(T.obs,(1:height(T))')&&isequal(size(use),[height(M) 1]));
if any(use&~M.original_support)
 row.reason="指定配对原先不具备偏置估计资格"; return
end
ids=unique([P.obs;M.obs_a(use);M.obs_b(use)]);
grid=sort(g.z_mm(:)); N=numel(grid); A=nan(height(T),2); data=cell(height(T),1);
row.min_z=N;
for i=ids'
 k=Z.fov==T.fov(i)&Z.id==T.id(i)&Z.fit_used;
 t=sortrows(Z(k,:),'z'); tag=sprintf('F%d / ID%d ',T.fov(i),T.id(i));
 if trim
  if height(t)<3 || t.z(1)~=grid(1) || t.z(end)~=grid(end) || ...
    any(abs(t.z+flipud(t.z)-grid(1)-grid(end))>1e-9)
   row.reason=string(tag)+"原有效 Z 不对称或端点缺失"; return
  end
  t=t(2:end-1,:);
 end
 row.min_z=min(row.min_z,height(t));
 if ~T.ok(i)||height(t)<c.min_z||any(t.n<c.min_frames)|| ...
   ~all(isfinite([t.u t.v t.sd_u t.sd_v]),'all')
  row.reason=string(tag)+"有效帧或 Z 不足，或原观测未通过"; return
 end
 fit=refine_z_fit(t.z,[t.u t.v],true(height(t),1),c,p,R);
 % 'before' fits the already frozen intersection without a second rejection.
 v=fit.before;
 if ~isempty(plane)
  if ~isfinite(plane(i))||plane(i)<min(t.z)||plane(i)>max(t.z)
   row.reason=string(tag)+"参考面缺失或超出有效 Z"; return
  end
  [s,w,h,e]=edge_derivative(t.z,[t.u t.v],plane(i));
  v.theta=1000*atan(p/1000*s*R'); v.rms=sqrt(mean(e.^2,1));
  v.U_global=2*p*norm(w)*sqrt(sum((e*R').^2,1)/(height(t)-3));
  assert(all(h<1));
 end
 if max([t.sd_u;t.sd_v])>c.max_frame_sd_px || any(v.rms>c.max_resid_px) || ...
   any(v.U_global>c.max_residual_U_mrad)||any(~isfinite(v.theta))
  row.reason=string(tag)+"固定支持集复算未通过单场限值"; return
 end
 A(i,:)=v.theta; data{i}=t;
end
% Adjacent FOVs form a tree. Solve the same constant-bias equations as run_fov_bias.
n=height(r.bias); B=zeros(height(E),n); mu=zeros(height(E),2);
row.min_pairs=Inf; row.max_shape_mrad=0; row.max_support_shift_mrad=0;
for j=1:height(E)
 ix=find(use&M.edge==E.edge(j)); row.min_pairs=min(row.min_pairs,numel(ix));
 tag=string(sprintf('F%d/F%d ',E.fov_a(j),E.fov_b(j)));
 if numel(ix)<max([2 r.config.cross.min_matches_per_edge r.config.bias.min_pairs_per_edge])
  row.reason=tag+"配对数不足"; return
 end
 D=A(M.obs_a(ix),:)-A(M.obs_b(ix),:);
 s=calc_relative_theta(table(D(:,1),D(:,2),'VariableNames',{'tx','ty'}));
 row.max_shape_mrad=max(row.max_shape_mrad,s.xy);
 if s.xy>r.config.bias.max_shape_rel_mrad
  row.reason=tag+"角度差矢量半极差超限"; return
 end
 for h=1:numel(ix)
  i=ix(h); a=data{M.obs_a(i)}; b=data{M.obs_b(i)};
  [z,ia,ib]=intersect(a.z,b.z);
  if numel(z)<c.min_z
   row.reason=tag+"配对共同 Z 不足"; return
  end
  K=[ones(size(z)) z]\[a.u(ia) a.v(ia) b.u(ib) b.v(ib)];
  if ~isempty(plane)
   planes=plane([M.obs_a(i) M.obs_b(i)]);
   if any(planes<min(z)|planes>max(z))
    row.reason=tag+"参考面超出共同 Z"; return
   end
   K(2,:)=[edge_derivative(z,[a.u(ia) a.v(ia)],planes(1)) ...
           edge_derivative(z,[b.u(ib) b.v(ib)],planes(2))];
  end
  angles=1000*atan(p/1000*R*reshape(K(2,:),2,2));
  shift=norm(angles(:,1)-angles(:,2)-D(h,:)');
  row.max_support_shift_mrad=max(row.max_support_shift_mrad,shift);
  if ~isfinite(shift)||shift>r.config.max_support_shift_mrad
   row.reason=tag+"共同 Z 倾角差变化超限"; return
  end
 end
 B(j,E.fov_a(j))=1; B(j,E.fov_b(j))=-1; mu(j,:)=mean(D,1);
end
cols=setdiff(1:n,r.summary.reference_fov);
assert(height(E)==n-1&&rank(B(:,cols))==n-1,'仅支持连通的相邻视场链');
bias=zeros(n,2); bias(cols,:)=B(:,cols)\mu;
Q=A(P.obs,:)-bias(P.fov,:);
s=calc_relative_theta(table(Q(:,1),Q(:,2),'VariableNames',{'tx','ty'}));
row.T_mrad=s.xy; row.obs_a=P.obs(s.pair(1)); row.obs_b=P.obs(s.pair(2));
if nargout>1
 D=zeros(height(E),height(T));
 for j=1:height(E)
  ix=find(use&M.edge==E.edge(j));
  for i=ix'
   D(j,M.obs_a(i))=D(j,M.obs_a(i))+1/numel(ix);
   D(j,M.obs_b(i))=D(j,M.obs_b(i))-1/numel(ix);
  end
 end
 H=zeros(n,height(E)); H(cols,:)=B(:,cols)\eye(height(E));
 L=zeros(height(P),height(T)); L(sub2ind(size(L),(1:height(P))',P.obs))=1;
 aux=struct('L',L-H(P.fov,:)*D,'angles',A,'corrected',Q,'pair',s.pair);
end
row.valid=true; row.reason="通过";
end
