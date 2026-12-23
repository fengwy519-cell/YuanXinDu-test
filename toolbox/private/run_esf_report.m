function d=run_esf_report(file,q)
% Read only the confirmed fusion record and use the measured ESF observations.
a=load(file,'r'); r=a.r;
validate_scan(q,r);
[d,ij]=uncertainty_diagnosis(r,q);
P=r.report.points; T=r.overlap_observations; S=d.Summary;
[ix,~,group]=unique(ij,'rows'); counts=accumarray(group,1);
i=ix(:,1); j=ix(:,2);
winners=table(P.fov(i),P.id(i),P.fov(j),P.id(j),counts,counts/S.draws, ...
 'VariableNames',{'fov_a','id_a','fov_b','id_b','count','fraction'});
d.Winners=sortrows(winners,'count','descend');
d.Draws=table(r.report.draws_mrad(:),P.obs(ij(:,1)),P.obs(ij(:,2)), ...
 'VariableNames',{'T_mrad','obs_a','obs_b'});
P.endpoint_fraction=accumarray(ij(:),1,[height(P) 1])/S.draws;
assert(abs(sum(P.endpoint_fraction)-2)<1e-10 && ...
 abs(mean(ismember(ij,find(P.worst)','rows'))-S.same_pair_fraction)<1e-10,'极值频率不一致');
S.method="ESF"; S.k=2; S.seed=r.report.seed; S.points=height(P);
S.span_x=S.x_max_mm-S.x_min_mm; S.span_y=S.y_max_mm-S.y_min_mm;
S.pixel_um=q.config.pixel_um; S.nframe=q.config.nframe;
S.result="单次扫描条件评定";
if S.review_seams>0, S.result="单次扫描条件评定，接缝待复核"; end
d.Summary=S; d.Points=P; d.Observations=T; d.Bias=r.bias;
d.Quality=q.patterns; d.Zstats=q.zstats;
d.Seams.max_support_shift_mrad=r.edges.max_support_shift_mrad;
d.version='0.9.10'; d.toolbox_version='1.5.1'; d.input=file; d.config=q.config; d.thresholds=q.refine_config;
d.extent_z=q.config.z_mm(:);
d.seed_label='迭代 · 逐帧外圆初值 (IsoData +0 DN)';
d.Summary.seed_method=string(d.seed_label);
d.Summary.nonconverged=nnz(q.frames.esf_status=="not_converged");
d.Summary.rejected_after_first=nnz(isfinite(q.frames.first_u)&~q.frames.ok);
d.Summary.frame_total=height(q.frames);
d.output=r.final_output;
tables=fullfile(d.output,'Tables'); mkdir(tables);
save(fullfile(d.output,'esf_report.mat'),'d','-v7.3');
for key=fieldnames(d)'
 v=d.(key{1});
 if istable(v)&&width(v)>0, writetable(v,fullfile(tables,[key{1} '.csv']),'Encoding','UTF-8'); end
end
fprintf('ESF   T = %.5f mrad   u = %.5f mrad   U(k=2) = %.5f mrad\n%s\n', ...
 S.relative_xy_mrad,S.u_cond_mrad,S.U_cond_k2_mrad,d.output);
write_esf_report(d);
end
