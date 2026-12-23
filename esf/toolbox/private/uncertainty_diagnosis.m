function [d,winner,fixed]=uncertainty_diagnosis(r,q)
% Replay the stored conditional simulation, then examine the raw seam errors.
T=r.overlap_observations; a=r.report; P=a.points; M=a.sensitivity; S=a.summary;
assert(r.summary.ready&&S.ready,'融合结果未通过核验');
C=[P.tx P.ty]; s=calc_relative_theta(P);
raw=[T.tx T.ty]; raw(~T.ok,:)=0;
assert(norm(C-a.L*raw,'fro')<1e-8&&abs(s.xy-S.relative_xy_mrad)<1e-8,'全场结果与单场输入不符');
opt=struct('draws',numel(a.draws_mrad),'seed',a.seed);
[~,~,draw,same,X,Y,winner]=field_simulation(q,T,a.L,C,s.pair,opt);
if nargout>=3
 % Same realisations as the global search, anchored at the observed endpoints.
 dl=a.L(s.pair(1),:)-a.L(s.pair(2),:);
 delta=C(s.pair(1),:)-C(s.pair(2),:);
 fixed=hypot(delta(1)+dl*X,delta(2)+dl*Y)/2;
end
err=max(abs(draw-a.draws_mrad(:)'));
assert(err<1e-8 && abs(std(draw)-S.u_cond_mrad)<1e-8 && ...
 abs(2*std(draw)-S.U_cond_k2_mrad)<1e-8,'无法复现保存的模拟，请核对版本和单场文件');
S.replay_max_error_mrad=err; S.draws=opt.draws;
S.p025_mrad=percentile(draw,.025); S.p975_mrad=percentile(draw,.975);
S.same_pair_fraction=mean(same); S.draw_mean_shift_mrad=mean(draw)-s.xy;
E=r.edges(:,{'edge','fov_a','fov_b','n_fit','centered_rms_xy','shape_rel_xy'});
E.sim_p95_mrad=nan(height(E),1); E.max_omit_abs_mrad=E.sim_p95_mrad;
E.review=false(height(E),1);
M=M(M.usable,:); M.omit_shift_mrad=M.omit_rel_xy_mrad-s.xy;
M.res_x_mrad=nan(height(M),1); M.res_y_mrad=M.res_x_mrad;
for j=1:height(E)
 k=M.edge==E.edge(j); assert(nnz(k)==E.n_fit(j)&&nnz(k)>=2);
 u=M.obs_a(k); v=M.obs_b(k);
 D=raw(u,:)-raw(v,:); D=D-mean(D,1);
 M.res_x_mrad(k)=D(:,1); M.res_y_mrad(k)=D(:,2);
 assert(abs(sqrt(mean(sum(D.^2,2)))-E.centered_rms_xy(j))<1e-8,'接缝统计量不符');
 dx=X(u,:)-X(v,:); dy=Y(u,:)-Y(v,:);
 sim=sqrt(mean((dx-mean(dx,1)).^2+(dy-mean(dy,1)).^2,1));
 E.sim_p95_mrad(j)=percentile(sim,.95);
 E.review(j)=E.centered_rms_xy(j)>E.sim_p95_mrad(j)+1e-10;
 E.max_omit_abs_mrad(j)=max(abs(M.omit_shift_mrad(k)));
end
S.review_seams=nnz(E.review);
d.Seams=E;
d.Pairs=M(:,{'edge','match_id','fov_a','id_a','fov_b','id_b','obs_a','obs_b', ...
 'res_x_mrad','res_y_mrad','omit_shift_mrad','omit_n'});
% Only representatives and contributors to bias are used for the Z profile.
keys=unique([P.obs;M.obs_a;M.obs_b]); Z=q.zstats;
Z=Z(Z.fit_used&ismember([Z.fov Z.id],[T.fov(keys) T.id(keys)],'rows'),:);
grid=sort(q.config.z_mm(:)); H=table();
for f=1:height(r.bias)
 for j=1:numel(grid)
  t=Z(Z.fov==f&Z.z==grid(j),:);
  v=nan(1,6);
  if ~isempty(t)
   R=[t.resid_u_after t.resid_v_after]*q.config.R';
   v=[median(R,1) std(R,0,1) median(t.sd_u) median(t.sd_v)];
   if height(t)<2, v(3:4)=NaN; end
  end
  H=[H;array2table([f grid(j) height(t) v],'VariableNames', ...
   {'fov','z_mm','n','median_x_px','median_y_px','sd_x_px','sd_y_px','median_frame_sd_u_px','median_frame_sd_v_px'})];
 end
end
d.ZProfile=H;
full=uncertainty_refit(r,q,Z,a.sensitivity.usable,false);
assert(full.valid&&abs(full.T_mrad-s.xy)<1e-8,'全窗固定点复算失败，请核对原始单场门限和数据');
trim=uncertainty_refit(r,q,Z,a.sensitivity.usable,true);
W=[full;trim]; W.window=["全窗";"两端各去一层"]; W.delta_T_mrad=W.T_mrad-s.xy;
W.pair_changed=W.valid&(W.obs_a~=full.obs_a|W.obs_b~=full.obs_b);
d.Window=W; S.trim_valid=trim.valid; S.delta_T_Z_mrad=W.delta_T_mrad(2);
d.Summary=S;
end

function x=percentile(v,p)
v=sort(v(:)); j=1+(numel(v)-1)*p; i=floor(j);
x=v(i)+(j-i)*(v(ceil(j))-v(i));
end
