function [S,points]=edge_modes(q,r,focus,local)
% Freeze representative IDs and original matches. Re-estimate every seam.
T=r.overlap_observations; M=r.report.sensitivity; P=r.report.points;
labels=["原算法" "仅 A1" "仅 A2" "对称 Z" "零面导数" "焦面导数" "局部半高"];
S=table(); points=table(); g=q.config;
cfg=struct('seed',r.report.seed,'draws',numel(r.report.draws_mrad));
for mode=0:6
 b=r; use=M.usable; Z=q.zstats; plane=[]; keep=true(height(P),1);
 if mode==1||mode==2
  k=string(T.type)=="A"+string(mode);
  keep=k(P.obs); use=use&k(M.obs_a)&k(M.obs_b);
 elseif mode==3
  for i=1:height(T)
   ix=find(Z.fov==T.fov(i)&Z.id==T.id(i)&Z.fit_used);
   z=Z.z(ix);
   Z.fit_used(ix)=any(abs(z+z')<1e-9,2);
  end
 elseif mode==4
  plane=zeros(height(T),1);
 elseif mode==5
  plane=focus;
 elseif mode==6&&~isempty(local)
  Z=local;
 end
 Q=P(keep,:); b.report.points=Q;
 tag="M"+string(mode);
 row=table(tag,labels(mode+1),height(Q),NaN,NaN,NaN,NaN,NaN,NaN,NaN,NaN,"", ...
  'VariableNames',{'mode','label','points','xmin','xmax','ymin','ymax','min_pairs','shape_mrad','T_mrad','U_k2_mrad','reason'});
 row.worst=""; row.valid=false;
 if ~isempty(Q)
  row.xmin=min(Q.x); row.xmax=max(Q.x); row.ymin=min(Q.y); row.ymax=max(Q.y);
 end
 row.min_pairs=min(arrayfun(@(j)nnz(use&M.edge==j),r.edges.edge));
 if height(Q)<2
  row.reason="代表点不足";
 elseif mode>=5&&isempty(local)
  row.reason="未读取原图";
 else
  [res,a]=uncertainty_refit(b,q,Z,use,false,plane);
  row.reason=res.reason;
  if res.valid
   t=T; t.tx=a.angles(:,1); t.ty=a.angles(:,2);
   tmp=q; tmp.zstats=Z;
   [~,~,draw]=field_simulation(tmp,t,a.L,a.corrected,a.pair,cfg,plane);
   row.T_mrad=res.T_mrad; row.U_k2_mrad=2*std(draw); row.valid=true;
   row.shape_mrad=res.max_shape_mrad;
   w=Q(a.pair,:);
   row.worst=string(sprintf('F%d/%d  F%d/%d',w.fov(1),w.id(1),w.fov(2),w.id(2)));
   part=Q(:,{'obs','fov','id','x','y'}); part.mode=repmat(tag,height(Q),1);
   part.tx=a.corrected(:,1); part.ty=a.corrected(:,2);
   points=[points;part]; %#ok<AGROW>
   if mode==0
    assert(max(abs(draw-r.report.draws_mrad(:)'))<1e-8&& ...
     abs(row.T_mrad-r.summary.relative_xy_mrad)<1e-8,'原算法复算不一致');
   end
  end
 end
 if mode==0, assert(row.valid,'原算法未复现 %s',char(row.reason)); end
 S=[S;row]; %#ok<AGROW>
end
end
