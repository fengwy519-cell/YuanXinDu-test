function change=review_omit_point(q,r,obs)
% One independent trial. Keep all bias matches and omit only one representative.
plan=pattern_review_plan(r,q);
row=plan.obs==obs;
assert(nnz(row)==1&&plan.include(row),'仅能对当前采用的代表点试算');
assert(nnz(plan.include)>2,'移除此点后不足两个测量点');
plan.include(row)=false; plan.note(row)="仅评估移除代表点的影响";
cfg=r.config; cfg.pattern_review=plan;
cfg.draws=numel(r.report.draws_mrad); cfg.seed=r.report.seed;
trial=run_field_fusion(q,cfg,true);
assert(trial.summary.ready,'移除此点后未通过融合检查');
a=r.report; b=trial.report;
assert(isequal(a.sensitivity.usable,b.sensitivity.usable)&& ...
 isequal(a.points.obs(a.points.obs~=obs),b.points.obs),'试算改变了偏置配对或其他代表点');
change=b.summary;
change.delta_T=change.relative_xy_mrad-a.summary.relative_xy_mrad;
change.delta_U=change.U_cond_k2_mrad-a.summary.U_cond_k2_mrad;
end
