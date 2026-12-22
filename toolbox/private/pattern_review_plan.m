function A=pattern_review_plan(r,q)
% Bind the review to the original observation order and acquisition.
assert(r.summary.ready && r.config.confirmed,'请打开已确认的 fusion.mat');
T=r.overlap_observations;
[ok,ix]=ismember([T.fov T.id],[q.patterns.fov q.patterns.id],'rows');
assert(all(ok)&&height(T)==height(q.patterns)&&isequaln(q.config,r.acquisition)&& ...
 isequaln(q.refine_config,r.single_config),'单视场配置或图案编号与融合结果不符');
P=q.patterns(ix,:); g=T.ok;
assert(isequal(P.ok,g)&&all(hypot(P.tx(g)-T.tx(g),P.ty(g)-T.ty(g))<1e-8),'单视场倾角与融合结果不符');
A=T(:,{'obs','fov','id','group','u_ref','v_ref','tx','ty'});
A.original=ismember(T.obs,r.report.points.obs);
A.include=A.original; A.block_bias=false(height(T),1);
A.note=strings(height(T),1); A.review_z=nan(height(T),1); A.review_frame=A.review_z;
if isfield(r.config,'pattern_review')
 old=r.config.pattern_review;
 A.block_bias=old.block_bias; A.note=old.note; A.review_z=old.review_z; A.review_frame=old.review_frame;
end
A.eligible=T.ok&T.infield&~T.group_conflict;
A.linked=false(height(T),1);
M=r.pairs;
for i=1:height(M)
 k=T.obs==M.obs_a(i)|T.obs==M.obs_b(i);
 if M.exclude_point(i), A.eligible(k)=false; end
 if M.original_support(i) && (~M.excluded(i)||any(A.block_bias(k))), A.linked(k)=true; end
end
end
