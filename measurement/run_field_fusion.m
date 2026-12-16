function r=run_field_fusion(source,c,trial)
% V0.8.5. Reuse frozen V0.7.3 measurements. No image processing.
r=[];
if nargin<3, trial=false; end
if nargin<1||isempty(source)
 [file,root]=uigetfile('results.mat','Select SingleFOV results.mat');
 if isequal(file,0), return; end
 source=fullfile(root,file);
end
if nargin<2, c=cfg_field_fusion(); end
if isstruct(source), q=source; else
 b=load(source,'results'); q=b.results; q.output=fileparts(char(source));
 if isempty(q.output), q.output=pwd; end
end
assert(isfield(q,'single_fov_version')&&strcmp(q.single_fov_version,'0.7.3'),'Expected V0.7.3 results.mat');
assert(numel(q.config.x_mm)>=2&&isfinite(c.max_support_shift_mrad)&&c.max_support_shift_mrad>=0,'Invalid scan or diagnostic limit');
a=c.cross; a.R=q.config.R; a.field_bounds_mm=q.config.field_bounds_mm;
for k={'min_frames','min_z','max_frame_sd_px','max_resid_px','max_residual_U_mrad'}
 a.(k{1})=q.refine_config.(k{1});
end
a.export_excel=false; a.export_plots=false; a.accept_matches=c.confirmed;
a.center_pair_displacements=true;
project=measurement_project_root(q.output);
label='Preview'; if c.confirmed, label='Confirm'; end
manual=isfield(c,'pattern_review');
if manual, label='Review'; end
if trial
 project=tempname; mkdir(project); cleanup=onCleanup(@()rmdir(project,'s'));
 c.plots=false;
end
out=measurement_run_dir(project,'03_FieldFusion',label);
x=run_cross_fov(q,a,fullfile(out,'Matching')); T=x.observations;
x.output=out;
% Refitting must not silently change the frozen population or angles.
[found,ix]=ismember([T.fov T.id],[q.patterns.fov q.patterns.id],'rows');
assert(all(found)&&height(T)==height(q.patterns),'Pattern IDs changed');
P=q.patterns(ix,:); use=T.ok;
assert(isequal(use,P.ok)&&all(hypot(T.tx(use)-P.tx(use),T.ty(use)-P.ty(use))<1e-8),'Frozen QC or angle mismatch');
M=x.matches; Z=q.zstats; V=table();
M.shared_tx=nan(height(M),1); M.shared_ty=M.shared_tx;
M.review_z=P.review_z(M.obs_a)|P.review_z(M.obs_b);
for i=1:height(M)
 A=Z(Z.fov==M.fov_a(i)&Z.id==M.id_a(i)&Z.fit_used,:);
 B=Z(Z.fov==M.fov_b(i)&Z.id==M.id_b(i)&Z.fit_used,:);
 [z,ia,ib]=intersect(A.z,B.z); n=numel(z);
 assert(n==M.n_common_z(i),'Inconsistent common Z mask');
 if n<3, continue; end
 Y=[A.u(ia) A.v(ia) B.u(ib) B.v(ib)]; design=[ones(n,1) z];
 K=design\Y; angles=1000*atan(q.config.pixel_um/1000*a.R*reshape(K(2,:),2,2));
 d=angles(:,1)-angles(:,2); M.shared_tx(i)=d(1); M.shared_ty(i)=d(2);
end
M.support_shift_mrad=hypot(M.shared_tx-M.dtx,M.shared_ty-M.dty);
M.sufficient=M.both_ok&M.n_common_z>=a.min_z&isfinite(M.support_shift_mrad);
% Keep original single-field angles for subtraction. Shared-Z fits audit sensitivity.
[M,x.dedup]=review_overlap_pairs(M,x.dedup,T,c);
if manual
 [M,x.dedup,T]=apply_pattern_review(M,x.dedup,T,c.pattern_review);
 x.observations=T;
end
x.matches=M; x.matches.both_ok=M.sufficient;
bc=c.bias; bc.matches_confirmed=c.confirmed; bc.export_plots=false; bc.export_excel=false;
b=run_fov_bias(x,bc,fullfile(out,'Bias')); E=b.edges;
E.max_support_shift_mrad=nan(height(E),1); E.review_pairs=zeros(height(E),1); E.excluded_pairs=zeros(height(E),1);
for j=1:height(E)
 k=M.edge==E.edge(j)&M.sufficient;
 if any(k), E.max_support_shift_mrad(j)=max(M.support_shift_mrad(k)); end
 E.excluded_pairs(j)=nnz(M.edge==E.edge(j)&M.excluded);
 E.valid_pairs(j)=nnz(k);
 E.review_pairs(j)=nnz(k&M.review_z);
end
E.step_mrad=hypot(E.bias_x,E.bias_y);
E.usable=E.status=="shape_consistent_candidate"&E.max_support_shift_mrad<=c.max_support_shift_mrad&E.n_fit>=a.min_matches_per_edge;
S=b.summary; S.ready=~S.low_confidence&&all(E.usable)&&x.summary.matches_reviewed&&x.summary.x_coverage_connected&&height(b.dedup)>=2;
S.excluded_pairs=nnz(M.excluded); S.excluded_points=nnz(M.exclude_point);
if manual
 S.review_removed=numel(setdiff(unique(T.group(T.ok&T.infield)),unique(b.dedup.group)));
 S.excluded_points=S.review_removed;
end
S.low_confidence=~S.ready; S.status="review";
if ~S.connected, S.status="disconnected";
elseif ~all(E.usable)||any(T.group_conflict), S.status="check_edges";
elseif S.ready, S.status="confirmed_candidate"; end
S.relative_xy_mrad=NaN; V=b.dedup;
if S.ready
 S.relative_xy_mrad=S.corrected_rel_xy; V.tx=V.tx_corrected; V.ty=V.ty_corrected;
else
 V=V([],:);
end
r=struct('version','0.8.5','output',out,'config',c,'summary',S,'edges',E,'pairs',M, ...
 'pair_zstats',x.pair_zstats,'bias',b.bias,'candidate',b.dedup,'fused',V,'worst_pairs',b.worst_pairs,'bias_output',b.output);
if S.connected&&height(b.dedup)>=2&&(~manual||S.ready)
 r.report=field_report(q,x,b,S,c);
end
r.overlap_observations=b.observations;
r.final_output=''; r.layout_version='0.9.2';
r.source_dir=q.output; r.matching_output=fullfile(out,'Matching');
r.acquisition=q.config; r.single_config=q.refine_config;
if trial, r.output=''; r.bias_output=''; r.matching_output=''; return; end
if manual, writetable(c.pattern_review,fullfile(out,'PatternReview.csv')); end
save(fullfile(out,'fusion.mat'),'r');
writetable(S,fullfile(out,'FusionSummary.csv'));
writetable(E,fullfile(out,'Overlap.csv')); writetable(M,fullfile(out,'PairAudit.csv'));
if c.plots, plot_field_fusion(x,b,E); plot_overlap_consistency(r); end
if S.ready
 r.selection=plot_field_selection(r);
 r.final_output=publish_field_results(project,r);
 save(fullfile(out,'fusion.mat'),'r');
 fprintf('Report: %s\n',r.final_output);
end
disp(S); disp(E(:,{'fov_a','fov_b','n_fit','bias_x','bias_y','step_mrad','shape_rel_xy','usable'}));
fprintf('Fusion output: %s\n',out);
end

