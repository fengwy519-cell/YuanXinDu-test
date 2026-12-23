function validate_scan(q,r)
% Reject stale or mismatched input pairs before opening the TIFF stacks.
assert(r.summary.ready&&r.config.confirmed&&~isfield(r.config,'pattern_review')&&isempty(r.config.exclude_key), ...
 '请使用未人工取舍、通过核验的确认结果。');
g=q.config; z=sort(g.z_mm(:)); nz=numel(z); nf=g.nframe;
P=q.patterns(:,{'fov','id','type','x','y','ok','qc_reason'});
n=height(P); fields=unique(P.fov); assert(~isempty(fields)&&numel(unique(z))==nz);
P.u_ref=nan(n,1); P.v_ref=nan(n,1);
for f=fields'
 a=q.detected{f}; k=P.fov==f;
 [found,j]=ismember(P.id(k),a.id); assert(all(found));
 P.u_ref(k)=a.u(j); P.v_ref(k)=a.v(j);
end
 assert(isequaln(r.acquisition,q.config)&&isequaln(r.single_config,q.refine_config), ...
  '单场和融合配置不符');
 T=r.overlap_observations; [ok,idx]=ismember([P.fov P.id],[T.fov T.id],'rows');
 assert(all(ok)&&height(T)==height(P)&&isequal(P.ok,T.ok(idx))&& ...
  isequal(P.u_ref,T.u_ref(idx))&&isequal(P.v_ref,T.v_ref(idx)),'融合图案不一致');
 k=P.ok; assert(all(hypot(q.patterns.tx(k)-T.tx(idx(k)),q.patterns.ty(k)-T.ty(idx(k)))<1e-8),'单场倾角不一致');
keys=[P.fov P.id]; assert(size(unique(keys,'rows'),1)==n);
F=q.frames; Z=q.zstats;
[ok,i]=ismember([F.fov F.id],keys,'rows'); [hit,j]=ismember(F.z,z);
assert(all(ok&hit)&&height(F)==n*nz*nf);
ix=sub2ind([nz nf n],j,F.frame,i);
assert(numel(unique(ix))==numel(ix),'检测到重复帧编号');
keep=false(nz,nf,n);
keep(ix)=F.stat_keep&F.ok&isfinite(F.u)&isfinite(F.v);
[ok,i]=ismember([Z.fov Z.id],keys,'rows'); [hit,j]=ismember(Z.z,z);
assert(all(ok&hit)&&height(Z)==n*nz);
[ord,ii]=sort(sub2ind([nz n],j,i)); assert(isequal(ord(:),(1:n*nz)'));
Z=Z(ii,:);
assert(isequal(double(Z.n(:)),reshape(sum(keep,2),[],1)),'逐帧掩码与 Z 统计不一致');
end
