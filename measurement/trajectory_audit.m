function d=trajectory_audit(q,r,opt)
% Include every reference. Use retained frames BEFORE the Z and pattern gates.
g=q.config; c=q.refine_config; z=sort(g.z_mm(:)); nz=numel(z); nf=g.nframe;
p=g.pixel_um; P=q.patterns(:,{'fov','id','type','x','y','ok','qc_reason'});
n=height(P); fields=unique(P.fov); assert(~isempty(fields)&&numel(unique(z))==nz);
P.obs=nan(n,1); P.representative=false(n,1); P.worst=false(n,1);
P.u_ref=nan(n,1); P.v_ref=nan(n,1);
for f=fields'
 a=q.detected{f}; k=P.fov==f;
 [found,j]=ismember(P.id(k),a.id); assert(all(found));
 P.u_ref(k)=a.u(j); P.v_ref(k)=a.v(j);
end
[M,P,source]=geometry(q,r,P);
keys=[P.fov P.id]; assert(size(unique(keys,'rows'),1)==n);
F=q.frames; Z=q.zstats;
[ok,i]=ismember([F.fov F.id],keys,'rows'); [hit,j]=ismember(F.z,z);
assert(all(ok&hit)&&height(F)==n*nz*nf);
ix=sub2ind([nz nf n],j,F.frame,i);
assert(numel(unique(ix))==numel(ix),'检测到重复帧编号');
U=nan(nz,nf,n); V=U; keep=false(nz,nf,n);
U(ix)=F.u; V(ix)=F.v; recognized=keep;
recognized(ix)=F.ok&isfinite(F.u)&isfinite(F.v); keep(ix)=F.stat_keep; keep=keep&recognized;
[ok,i]=ismember([Z.fov Z.id],keys,'rows'); [hit,j]=ismember(Z.z,z);
assert(all(ok&hit)&&height(Z)==n*nz);
[ord,ii]=sort(sub2ind([nz n],j,i)); assert(isequal(ord(:),(1:n*nz)'));
Z=Z(ii,:);
assert(isequal(double(Z.n(:)),reshape(sum(keep,2),[],1)),'逐帧掩码与 Z 统计不一致');
[~,~,~,names]=trajectory_fit(z,nan(nz,2),p);
A=nan(n,numel(names)); Y=nan(nz,2,n); R=Y; Q=Y;
for i=1:n
 Y(:,:,i)=means(U(:,:,i),V(:,:,i),keep(:,:,i),c.min_frames,g.R);
 [A(i,:),R(:,:,i),Q(:,:,i)]=trajectory_fit(z,Y(:,:,i),p);
end
P=[P array2table(A,'VariableNames',names)];
P.analyzed=isfinite(P.linear_rms_px);
% Separate geometry-only comparison, including Z groups suppressed by frame QC.
before=nan(nz,2,n); rawFit=nan(n,4);
for i=1:n
 raw=means(U(:,:,i),V(:,:,i),recognized(:,:,i),c.min_frames,g.R);
 [val,before(:,:,i)]=trajectory_fit(z,raw,p);
 rawFit(i,:)=val([1 4 6 7]);
end
P=[P array2table(rawFit,'VariableNames',{'raw_n_z','raw_rms_px','raw_cx','raw_cy'})];
P.n_z_original=sum(reshape(Z.fit_used,nz,n),1)';
P.curvature_norm=hypot(P.cx_px_mm2,P.cy_px_mm2);
P.quadratic_share=nan(n,1);
nonzero=P.linear_rms_px>1e-10;
P.quadratic_share(nonzero)=1-(P.quadratic_rms_px(nonzero)./P.linear_rms_px(nonzero)).^2;
L=Z(:,{'fov','id','z','n','n_raw','frame_status','fit_used','z_flag'});
L.raw_rx_px=reshape(before(:,1,:),[],1); L.raw_ry_px=reshape(before(:,2,:),[],1);
L.audit_used=reshape(isfinite(Y(:,1,:)),[],1);
L.x_px=reshape(Y(:,1,:),[],1); L.y_px=reshape(Y(:,2,:),[],1);
L.rx_px=reshape(R(:,1,:),[],1); L.ry_px=reshape(R(:,2,:),[],1);
L.qrx_px=reshape(Q(:,1,:),[],1); L.qry_px=reshape(Q(:,2,:),[],1);
% Cross-pattern medians describe the overall trend only. Exclude the target
% from its peer trace. Paired comparisons below use identical supports.
Common=table(); S=table(); L.peer_x_px=nan(height(L),1); L.peer_y_px=L.peer_x_px;
for f=fields'
 k=find(P.fov==f&P.analyzed); count=sum(isfinite(R(:,1,k)),3);
 m=nan(nz,2);
 if ~isempty(k), m=median(R(:,:,k),3,'omitnan'); end
 m(count<3,:)=NaN;
 Common=[Common;table(repmat(f,nz,1),z,count,m(:,1),m(:,2), ...
  'VariableNames',{'fov','z','n','median_x_px','median_y_px'})];
 for i=k'
  others=k(k~=i); if numel(others)<3, continue; end
  a=median(R(:,:,others),3,'omitnan'); a(sum(isfinite(R(:,1,others)),3)<3,:)=NaN;
  L{(i-1)*nz+(1:nz),{'peer_x_px','peer_y_px'}}=a;
 end
 for typ=unique(P.type(P.fov==f))'
  a=P.fov==f&P.type==typ; b=a&P.analyzed;
  S=[S;table(f,typ,nnz(a),nnz(a&P.ok),nnz(b),nnz(b&~P.ok), ...
   median(P.linear_rms_px(b)),median(P.quadratic_rms_px(b)), ...
   median(P.cx_px_mm2(b)),median(P.cy_px_mm2(b)), ...
   'VariableNames',{'fov','type','detected','qualified','analyzed','analyzed_rejected', ...
   'median_linear_px','median_quad_px','median_cx','median_cy'})];
 end
end
% Every same-field pair is differenced on exactly the same TIFF pages.
pairs=zeros(0,2);
for f=fields'
 k=find(P.fov==f&P.analyzed);
 if numel(k)>=2, pairs=[pairs;nchoosek(k(:)',2)]; end
end
B=nan(size(pairs,1),12); d.neighbor_traces=nan(nz,6,size(pairs,1));
for h=1:size(pairs,1)
 i=pairs(h,1); j=pairs(h,2); m=keep(:,:,i)&keep(:,:,j);
 a=means(U(:,:,i),V(:,:,i),m,c.min_frames,g.R);
 b=means(U(:,:,j),V(:,:,j),m,c.min_frames,g.R);
 [B(h,:),d.neighbor_traces(:,:,h)]=contrast(z,a,b,p);
end
D=pair_table(P,pairs,B); D.near_a=false(height(D),1); D.near_b=D.near_a;
P.neighbors=zeros(n,1); P.near_delta_rms_px=nan(n,1);
for i=1:n
 k=find(any(pairs==i,2)&isfinite(D.delta_rms_px));
 [~,order]=sort(D.distance_mm(k)); k=k(order(1:min(3,end)));
 if isempty(k), continue; end
 P.neighbors(i)=numel(k); P.near_delta_rms_px(i)=median(D.delta_rms_px(k));
 D.near_a(k(pairs(k,1)==i))=true; D.near_b(k(pairs(k,2)==i))=true;
end
% Separate scans of an overlap: match Z, never treat frame numbers as simultaneous.
[fa,ia]=ismember([M.fov_a M.id_a],keys,'rows');
[fb,ib]=ismember([M.fov_b M.id_b],keys,'rows'); assert(all(fa&fb));
B=nan(height(M),12); d.overlap_traces=nan(nz,6,height(M));
for h=1:height(M)
 [B(h,:),d.overlap_traces(:,:,h)]=contrast(z,Y(:,:,ia(h)),Y(:,:,ib(h)),p);
end
O=pair_table(P,[ia ib],B); O.match_id=M.match_id;
O.origin=repmat(source,height(M),1);
if ismember('sufficient',M.Properties.VariableNames), O.bias_used=M.sufficient; end
d.Summary=S; d.Common=Common; d.Tracks=L; d.Neighbors=D; d.Overlap=O;
d.R=g.R; d.pixel_um=p; d.min_frames=c.min_frames; d.match_source=source;
[d.Thresholds,d.Cache]=trajectory_thresholds(q,P,z,U,V,keep,opt);
P.max_threshold_delta_px=nan(n,1); P.max_threshold_delta_mrad=nan(n,1);
if ~isempty(d.Thresholds)
 H=d.Thresholds;
 for i=1:n
  k=H.fov==P.fov(i)&H.id==P.id(i)&isfinite(H.delta_rms_px);
  if any(k)
   P.max_threshold_delta_px(i)=max(H.delta_rms_px(k));
   P.max_threshold_delta_mrad(i)=max(H.delta_theta_mrad(k));
  end
 end
end
d.Points=P;
% A compact view of patterns that need explanation. No automatic rejection.
ix=sortrows(P(P.analyzed,:),'linear_rms_px','descend');
d.Inspection=ix(:,{'obs','fov','id','type','ok','qc_reason','representative','worst','n_z', ...
 'linear_rms_px','quadratic_rms_px','quadratic_share','near_delta_rms_px','max_threshold_delta_px','max_threshold_delta_mrad'});
d.z=z;
end

function a=means(u,v,mask,nmin,R)
u(~mask)=NaN; v(~mask)=NaN;
a=[mean(u,2,'omitnan') mean(v,2,'omitnan')]*R';
a(sum(mask,2)<nmin,:)=NaN;
end

function [w,trace]=contrast(z,a,b,p)
mask=all(isfinite([a b]),2); a(~mask,:)=NaN; b(~mask,:)=NaN;
[x,ra]=trajectory_fit(z,a,p); [y,rb]=trajectory_fit(z,b,p); [v,rd]=trajectory_fit(z,a-b,p);
trace=[ra rb rd];
w=[v(1:3) x(4) y(4) v(4) v(5) x(6:7) y(6:7) norm(x(6:7)-y(6:7))];
end

function t=pair_table(P,pairs,B)
i=pairs(:,1); j=pairs(:,2);
t=table(P.fov(i),P.id(i),P.fov(j),P.id(j),hypot(P.x(i)-P.x(j),P.y(i)-P.y(j)), ...
 'VariableNames',{'fov_a','id_a','fov_b','id_b','distance_mm'});
t=[t array2table(B,'VariableNames',{'n_z','z_min_mm','z_max_mm','rms_a_px','rms_b_px', ...
 'delta_rms_px','delta_quad_rms_px','cx_a','cy_a','cx_b','cy_b','delta_c_norm'})];
end

function [M,P,source]=geometry(q,r,P)
if ~isempty(r)
 assert(isequaln(r.acquisition,q.config)&&isequaln(r.single_config,q.refine_config), ...
  '单场和融合配置不符');
 T=r.overlap_observations; [ok,idx]=ismember([P.fov P.id],[T.fov T.id],'rows');
 assert(all(ok)&&height(T)==height(P)&&isequal(P.ok,T.ok(idx))&& ...
  isequal(P.u_ref,T.u_ref(idx))&&isequal(P.v_ref,T.v_ref(idx)),'融合图案不一致');
 k=P.ok; assert(all(hypot(q.patterns.tx(k)-T.tx(idx(k)),q.patterns.ty(k)-T.ty(idx(k)))<1e-8),'单场倾角不一致');
 P.obs=T.obs(idx); P.x=T.x(idx); P.y=T.y(idx);
 if r.summary.ready
  P.representative=ismember(P.obs,r.report.points.obs);
  P.worst=ismember(P.obs,r.report.worst.obs);
 end
 M=r.pairs; source="融合配对"; return
end
% Standalone results have no confirmed matches. Use the original mutual gate
% only for a uniform crop, label all pairs as provisional.
source="几何候选"; G=q.coverage; p=q.config.pixel_um/1000;
G.xmin=G.stage_x_mm-G.width_px*p/2; G.xmax=G.stage_x_mm+G.width_px*p/2;
G.ymin=-G.height_px*p/2; G.ymax=-G.ymin;
if numel(unique(G.height_px))>1||(isfield(q.config,'crop_y_start_px')&&~isempty(q.config.crop_y_start_px)&&numel(unique(q.config.crop_y_start_px))>1)
 source="裁切不同，需融合记录"; G=G(1,:);
end
[M,~,~]=match_cross_fov(P,G,cfg_cross_fov());
end
