function a=rank_center_quality(source,c,out)
% V0.6.9.2: Chinese report labels; ranking and selected evaluation unchanged.
manifest_root='';
if nargin<1||isempty(source)
 [f,p]=uigetfile('study_manifest.mat','Select Outer study manifest'); if isequal(f,0), a=[]; return; end
 source=fullfile(p,f);
end
if ischar(source)||isstring(source)
 [p,n]=fileparts(char(source));
 if strcmp(n,'study_manifest')
  m=load(char(source)); source=m.studies; manifest_root=p;
  if ~exist('c','var')||isempty(c), c=m.c; end
 end
end
if ~iscell(source), source={source}; end
R=cell(size(source));
for s=1:numel(source)
 if isstruct(source{s}), R{s}=source{s}; else, b=load(source{s},'r'); R{s}=b.r; end
end
if ~exist('c','var')||isempty(c), c=R{1}.config; c.x_mm=cellfun(@(r)r.config.x_mm(1),R); end
if nargin<3||isempty(out)
 if isempty(manifest_root), manifest_root=fileparts(fileparts(R{1}.output)); end
 stem=fullfile(manifest_root,['ReRank_' datestr(now,'yyyymmdd_HHMMSS')]); out=stem; k=1;
 while isfolder(out), out=sprintf('%s_%02d',stem,k); k=k+1; end; mkdir(out);
end
assert(isfolder(out),'Missing output directory');
% Merge newly introduced options into historical saved configurations.
def=cfg_raw_measurement(); o=c.center_quality;
for k=fieldnames(def.center_quality)', if ~isfield(o,k{1}), o.(k{1})=def.center_quality.(k{1}); end; end
c.center_quality=o; if ~isfield(c,'partial_min_arc_deg'), c.partial_min_arc_deg=def.partial_min_arc_deg; end
V=R{1}.variants;
assert(o.min_frame_fraction>0&&o.min_frame_fraction<=1&&o.min_coverage>0&&o.min_coverage<=1&&o.min_z>=2,'Invalid quality settings');
assert(o.min_compared_fraction>0&&o.min_compared_fraction<=1&&o.min_fov_compared_fraction>0&&o.min_fov_compared_fraction<=1,'Invalid comparison fraction');
assert(~isempty(V),'No threshold candidates');
% Every scanned setting is independently eligible, including endpoints.
C=table(); J=(1:height(V))';
for s=1:numel(R)
 rr=R{s}; assert(isequal(rr.variants,V),'Inconsistent scan configurations');
 assert(rr.config.nframe>=2&&numel(rr.config.z_mm)>=o.min_z,'Insufficient acquisition');
 for key={'threshold_method','threshold_offset_dn','threshold_fixed_dn','threshold_hist_bins','denoise_median_size'}
  k=key{1}; assert(isequal(rr.config.(k),c.(k)),'Scan configuration mismatch: %s',k);
 end
end
for j=1:height(V)
 if V.threshold_method(j)=="fixed", dn=c.threshold_fixed_dn+V.delta_DN(j); else, dn=c.threshold_offset_dn+V.delta_DN(j); end
 C=[C;table(j,V.threshold_method(j),dn,'VariableNames',{'candidate','threshold_method','configured_DN'})];
end
nc=height(C); ns=numel(R); D=table(); fullMasks=cell(ns,nc); allMasks=fullMasks; M=table();
for s=1:ns
 r=R{s}; nz=numel(r.config.z_mm); n=sum(r.motion_ok,2); nf=r.config.nframe;
 M=[M;table(repmat(s,nz,1),repmat(r.config.x_mm(1),nz,1),r.config.z_mm(:),n,n/nf,'VariableNames',{'fov','x_mm','z','motion_valid_frames','motion_valid_fraction'})];
end
% First screen by all available complete/partial frames, independent of motion.
for s=1:ns
 r=R{s}; np=height(r.reference); nz=numel(r.config.z_mm); nf=r.config.nframe;
 need=max(2,ceil(o.min_frame_fraction*nf));
 for j=1:nc
  vj=J(j); u=reshape(r.centers(:,:,:,vj,:),np,nz,nf,2);
  er=reshape(r.circle_rms(:,:,:,vj),np,nz,nf);
  actual=reshape(r.thresholds(:,:,vj),1,nz,nf);
  % Saturated/clamped thresholds have no usable grayscale separation.
  allgood=reshape(r.ok(:,:,:,vj),np,nz,nf)&all(isfinite(u),4)&isfinite(er)&isfinite(actual)&actual>0&actual<65535;
  if C.threshold_method(j)=="fixed"&&(C.configured_DN(j)<=0||C.configured_DN(j)>=65535), allgood(:)=false; end
  fullgood=allgood&reshape(r.arc(:,:,:,vj),np,nz,nf)==360;
  allMasks{s,j}=allgood; fullMasks{s,j}=fullgood;
  for p=1:np
   g=reshape(allgood(p,:,:),nz,nf); f=reshape(fullgood(p,:,:),nz,nf);
   cov=mean(g(:)); n=nnz(sum(g,2)>=need); valid=n>=o.min_z&&cov>=o.min_coverage;
   D=[D;table(j,s,r.config.x_mm(1),r.reference.id(p),string(r.reference.type(p)),r.reference.u(p),r.reference.v(p), ...
    cov,mean(f(:)),mean(g(:)&~f(:)),n,valid,NaN,NaN,NaN,NaN,false, ...
    'VariableNames',{'candidate','fov','x_mm','id','type','u_ref','v_ref','coverage','full_coverage','partial_gain','valid_z','available','raw_SD_px','repeat_SD_px','circle_RMS90_px','comparison_coverage','compared'})];
  end
 end
end
C.available_fraction=nan(nc,1); C.eligible=false(nc,1);
D.comparison_reason=repmat("not_evaluated",height(D),1); D.comparison_reasons=D.comparison_reason;
for key={'available_frames','full_frames','common_full_frames','comparison_frames','lost_geometry_frames','lost_partial_frames','lost_common_frames','lost_motion_frames','full_z','common_full_z','comparison_z'}
 D.(key{1})=zeros(height(D),1);
end
for j=1:nc
 t=D(D.candidate==j,:); C.available_fraction(j)=mean(t.available); C.eligible(j)=all(t.available);
end
% Fixed common full-circle frames across all provisionally eligible candidates.
% No candidate wins by losing difficult frames. If support fails, no recommendation.
pool=find(C.eligible); if isempty(pool), pool=(1:nc)'; end
for s=1:ns
 r=R{s}; np=height(r.reference); nz=numel(r.config.z_mm); nf=r.config.nframe; need=max(2,ceil(o.min_frame_fraction*nf));
 common=true(np,nz,nf); for j=pool', common=common&fullMasks{s,j}; end
 for p=1:np
  fixed=reshape(common(p,:,:),nz,nf)&r.motion_ok;
  for j=1:nc
   % Ineligible candidates are scored on their intersection with the fixed support, diagnostic only.
   own=reshape(allMasks{s,j}(p,:,:),nz,nf); full=reshape(fullMasks{s,j}(p,:,:),nz,nf);
   shared=reshape(common(p,:,:),nz,nf);
   mask=fixed&full;
   diag=center_comparison_diagnostics(own,full,shared,r.motion_ok,need,o.min_z,o.min_coverage);
   U=reshape(r.centers(p,:,:,J(j),:),nz,nf,2);
   e=reshape(r.circle_rms(p,:,:,J(j)),nz,nf);
   q=center_repeatability_metrics(U,e,mask,r.motion,need,o.min_z);
   row=D.candidate==j&D.fov==s&D.id==r.reference.id(p);
   D.raw_SD_px(row)=q.sd_raw; D.repeat_SD_px(row)=q.sd; D.circle_RMS90_px(row)=q.rms90;
   D.comparison_coverage(row)=mean(mask(:)); D.compared(row)=q.valid&&mean(mask(:))>=o.min_coverage;
   for key={'available_frames','full_frames','common_full_frames','comparison_frames','lost_geometry_frames','lost_partial_frames','lost_common_frames','lost_motion_frames','full_z','common_full_z','comparison_z'}
    D.(key{1})(row)=diag.(key{1});
   end
   D.comparison_reason(row)=diag.reason; D.comparison_reasons(row)=diag.reasons;
   if ~D.compared(row)&&diag.reason=="ok", D.comparison_reason(row)="invalid_metric"; D.comparison_reasons(row)="invalid_metric"; end
  end
 end
end
F=table();
for key={'repeat_SD90_px','repeat_SDmax_px','raw_SD90_px','circle_RMS90_px','circle_RMSmax_px','worst_FOV_SD90_px','worst_FOV_RMS90_px','compared_fraction','partial_gain','min_FOV_compared_fraction'}
 C.(key{1})=nan(nc,1);
end
for j=1:nc
 t=D(D.candidate==j,:); g=t.compared; C.compared_fraction(j)=mean(g); C.eligible(j)=C.eligible(j)&&C.compared_fraction(j)+1e-12>=o.min_compared_fraction;
 C.repeat_SD90_px(j)=quality_p90(t.repeat_SD_px(g)); C.raw_SD90_px(j)=quality_p90(t.raw_SD_px(g)); C.circle_RMS90_px(j)=quality_p90(t.circle_RMS90_px(g)); C.partial_gain(j)=mean(t.partial_gain);
 if any(g), C.repeat_SDmax_px(j)=max(t.repeat_SD_px(g)); C.circle_RMSmax_px(j)=max(t.circle_RMS90_px(g)); end
 fs=nan(ns,1); fr=fs; ffrac=fs;
 for s=1:ns
  d=t(t.fov==s,:); v=d.compared; fs(s)=quality_p90(d.repeat_SD_px(v)); fr(s)=quality_p90(d.circle_RMS90_px(v)); ffrac(s)=mean(v);
  F=[F;table(j,s,d.x_mm(1),mean(d.available),mean(v),fs(s),fr(s),mean(d.partial_gain), ...
   'VariableNames',{'candidate','fov','x_mm','available_fraction','compared_fraction','repeat_SD90_px','circle_RMS90_px','partial_gain'})];
 end
 C.min_FOV_compared_fraction(j)=min(ffrac);
 C.eligible(j)=C.eligible(j)&&all(ffrac+1e-12>=o.min_fov_compared_fraction)&&all(isfinite(fs))&&all(isfinite(fr));
 if all(isfinite(fs)), C.worst_FOV_SD90_px(j)=max(fs); end
 if all(isfinite(fr)), C.worst_FOV_RMS90_px(j)=max(fr); end
end
% Two independent objectives: worst-field SD and worst-field circle RMS.
% Pareto front exposes tradeoffs; recommendation uses explicit SD priority.
v=C.worst_FOV_SD90_px; u=C.worst_FOV_RMS90_px;
C.pareto=false(nc,1);
for j=find(C.eligible)'
 C.pareto(j)=~any(C.eligible&v<=v(j)&u<=u(j)&(v<v(j)|u<u(j)));
end
v(~isfinite(v))=Inf; u(~isfinite(u))=Inf;
s=C.repeat_SD90_px; s(~isfinite(s))=Inf; t=C.circle_RMS90_px; t(~isfinite(t))=Inf;
[~,ix]=sortrows([-double(C.eligible),v,u,s,t,-C.compared_fraction,-C.available_fraction],[1 2 3 4 5 6 7]);
C=C(ix,:); C.rank=(1:height(C))'; C=C(:,[width(C) 1:width(C)-1]); best=C(1,:);
recommended=[]; validation=table(); validationSummary=table();
partialStatus="not_run"; partialMessage=""; formalCoverage=table();
% Algorithm selection is independent of the later partial validation.
if best.eligible&&isfinite(best.worst_FOV_SD90_px)
 recommended=c; recommended.method='outer'; recommended.threshold_method=char(best.threshold_method);
 if best.threshold_method=="fixed", recommended.threshold_fixed_dn=best.configured_DN; else, recommended.threshold_offset_dn=best.configured_DN; end
 recommended.partial_circle_enable=false;
 if o.validate_partial
  try
   [validation,validationSummary,pass]=validate_partial_circle(R,recommended);
   recommended.partial_circle_enable=pass;
   if pass, partialStatus="passed"; else, partialStatus="failed"; end
  catch ME
   partialStatus="unavailable"; partialMessage=string(ME.message);
   warning('Partial validation unavailable; algorithm recommendation retained: %s',ME.message);
  end
 else, partialStatus="skipped"; end
 % Estimate nominal central-threshold coverage for the selected algorithm.
 % This is advisory; formal measurement has separate QC and focus selection.
 j=best.candidate;
 for s=1:ns
  rr=R{s}; nz=numel(rr.config.z_mm); nf=rr.config.nframe; need=max(2,ceil(o.min_frame_fraction*nf));
  for p=1:height(rr.reference)
   g=reshape(rr.ok(p,:,:,J(j)),nz,nf);
   ar=reshape(rr.arc(p,:,:,J(j)),nz,nf);
   uv=reshape(rr.centers(p,:,:,J(j),:),nz,nf,2);
   actual=reshape(rr.thresholds(:,:,J(j)),nz,nf);
   g=g&all(isfinite(uv),3)&isfinite(actual)&actual>0&actual<65535;
   if ~recommended.partial_circle_enable, g=g&ar==360; end
   cov=mean(g(:)); nn=nnz(sum(g,2)>=need); available=cov>=o.min_coverage&&nn>=o.min_z;
   formalCoverage=[formalCoverage;table(s,rr.config.x_mm(1),rr.reference.id(p),cov,nn,available, ...
    'VariableNames',{'fov','x_mm','id','nominal_coverage','nominal_valid_z','nominal_available'})];
  end
 end
 if any(~formalCoverage.nominal_available), warning('Algorithm recommended, but some patterns need formal coverage review with partial setting as selected.'); end
end
% Evaluate selected candidate independently AFTER the recommendation and partial switch.
% When no recommendation exists, show the leading candidate in exploratory mode,
% with partial disabled. This must never feed back into ranking.
selectedPartial=false; selectedStatus="exploratory";
if ~isempty(recommended)
 selectedPartial=recommended.partial_circle_enable; selectedStatus="recommended";
end
[sp,sf,ss]=evaluate_selected_field_quality(R,best.candidate,c,selectedPartial);
sx=sp(~sp.valid,:);
overview=C(:,{'rank','threshold_method','configured_DN','available_fraction','compared_fraction','min_FOV_compared_fraction','worst_FOV_SD90_px','repeat_SD90_px','worst_FOV_RMS90_px','circle_RMS90_px','pareto','eligible','candidate'});
bp=D(D.candidate==best.candidate,:); bf=F(F.candidate==best.candidate,:); exclusions=bp(~bp.compared,:);
a=struct('output',out,'options',o,'overview',overview,'ranking',C,'pattern_details',D,'fov_details',F,'best_candidate',best,'recommended_cfg',recommended,'partial_validation',validation,'partial_summary',validationSummary,'partial_status',partialStatus,'partial_message',partialMessage,'formal_coverage',formalCoverage,'comparison_exclusions',exclusions,'motion_quality',M,'selected_patterns',sp,'selected_fovs',sf,'selected_summary',ss,'selected_exclusions',sx,'selected_status',selectedStatus);
save(fullfile(out,'center_quality.mat'),'a','-v7.3');
writetable(overview,fullfile(out,'recommendation.csv')); writetable(bp,fullfile(out,'best_patterns.csv')); writetable(M,fullfile(out,'motion_quality.csv')); writetable(exclusions,fullfile(out,'comparison_exclusions.csv'));
writetable(sp,fullfile(out,'selected_patterns.csv')); writetable(sf,fullfile(out,'selected_fovs.csv')); writetable(ss,fullfile(out,'selected_summary.csv')); writetable(sx,fullfile(out,'selected_exclusions.csv'));
if ~isempty(formalCoverage), writetable(formalCoverage,fullfile(out,'formal_coverage_preview.csv')); end
if c.export_excel
 xl=fullfile(out,'center_quality.xlsx');
 writetable(overview,xl,'Sheet','Recommendation'); writetable(bf,xl,'Sheet','BestFOVs'); writetable(bp,xl,'Sheet','BestPatterns'); writetable(C,xl,'Sheet','AllCandidates'); writetable(D,xl,'Sheet','AllPatterns'); writetable(M,xl,'Sheet','MotionQuality'); writetable(exclusions,xl,'Sheet','ComparisonExclusions');
 writetable(sp,xl,'Sheet','SelectedPatterns'); writetable(sf,xl,'Sheet','SelectedFOVs'); writetable(ss,xl,'Sheet','SelectedSummary'); writetable(sx,xl,'Sheet','SelectedExclusions');
 if ~isempty(formalCoverage), writetable(formalCoverage,xl,'Sheet','FormalCoveragePreview'); end
 stat=table(partialStatus,partialMessage,'VariableNames',{'status','message'}); writetable(stat,xl,'Sheet','PartialStatus');
 settings=table(o.min_compared_fraction,o.min_fov_compared_fraction,o.min_frame_fraction,o.min_z,o.min_coverage,'VariableNames',{'min_compared_fraction','min_fov_compared_fraction','min_frame_fraction','min_z','min_coverage'}); writetable(settings,xl,'Sheet','Settings');
 if ~isempty(validation), writetable(validation,xl,'Sheet','PartialTests'); writetable(validationSummary,xl,'Sheet','PartialSummary'); end
 guide={ ...
 'available_fraction','初筛有效Pattern比例：当前候选自身完整圆及待验证部分圆均可计入，满足每Z帧数、有效Z数、总体帧覆盖率，尚未限制公共帧和运动有效性'; ...
 'compared_fraction','共同可比较Pattern比例：所有进入公共比较池的候选共同有效完整圆帧且运动有效，满足覆盖约束的Pattern数除以全部参考Pattern数'; ...
 'worst_FOV_SD90_px','最差FOV的定位重复性SD P90，主排序指标'; ...
 'worst_FOV_RMS90_px','最差FOV的外圆拟合RMS P90，次排序指标'; ...
 'pareto','合格候选中在最差FOV SD及RMS两目标上非支配'; ...
 'repeat_SD90_px','同Z运动补偿后二维中心SD均方根，跨Pattern P90'; ...
 'raw_SD90_px','在相同共同有效帧和有效Z组上，不减去同Z原灰度配准整体位移时的二维中心SD均方根，再跨Pattern取P90；不是原图灰度SD'; ...
 'circle_RMS90_px','与SD相同有效Z和帧上的径向RMS P90，再跨Pattern P90'; ...
 'eligible','全部Pattern满足初筛，且全局及单FOV共同完整圆比较比例达到设置值；不等于计量验收'; ...
 'min_FOV_compared_fraction','单视场最低可比较率：分别计算每个FOV内可比较Pattern数/该FOV参考Pattern总数后取最小值'; ...
 'comparison_reason','首要不可比较原因：geometry_insufficient初筛不足；partial_clipping部分圆损失；common_support_loss跨候选公共帧损失；motion_invalid配准损失；too_few_z有效Z不足；low_frame_coverage覆盖不足；invalid_metric计算无效'; ...
 'comparison_reasons','全部检测到的不足原因（可同时存在）'; ...
 'lost_geometry_frames','当前阈值识别失败或实际阈值到达灰度边界的帧数'; ...
 'lost_partial_frames','当前阈值识别成功但为部分圆的帧数'; ...
 'lost_common_frames','本候选完整圆与公共完整圆交集损失帧数'; ...
 'lost_motion_frames','公共完整圆因配准无效损失帧数'; ...
 'nominal_available','选定中心阈值、选定部分圆开关下的预估数据覆盖；非正式测量合格性'; ...
 'partial_gain','当前阈值识别成功的部分圆帧占全部帧的比例'; ...
 'BestPatterns / BestFOVs','排名第一候选在共同完整圆数据集上的统计，仅用于公平排名'; ...
 'SelectedPatterns / SelectedFOVs','排名第一候选自身有效数据的独立统计；部分圆仅验证通过后纳入'; ...
 'geometry_coverage','当前参数和部分圆开关下几何识别有效帧数除以总帧数'; ...
 'metric_coverage','几何有效且运动补偿有效帧数除以总帧数'; ...
 'used_coverage','满足每Z最少有效帧数的Z组内有效帧数除以总帧数'; ...
 'valid','当前参数自身达到每Z帧数、有效Z数量及总体覆盖门限，且SD/RMS可计算；非正式远心度验收'; ...
 'reason / reasons','当前参数自身不足原因：recognition_insufficient识别不足、partial_disabled部分圆未启用、motion_invalid配准失败、too_few_z有效Z不足、low_frame_coverage覆盖不足、invalid_metric计算无效'; ...
 'used_partial_frames','用于统计的有效Z组中实际纳入的部分圆帧数；FOV及总表仅汇总valid Pattern'};
 writetable(cell2table(guide,'VariableNames',{'Field','Definition_CN'}),xl,'Sheet','Guide_CN');
end
plot_algorithm_selection(a,R);
disp(overview(1:min(10,height(overview)),:));
if isempty(recommended), warning('没有满足条件的推荐参数，请检查数据覆盖率和运动补偿有效性。');
else, fprintf('推荐 Outer / %s / DN %.0f | 最差视场 SD90 %.4f px | 最差视场 RMS90 %.4f px | 部分圆启用 %d\n',char(best.threshold_method),best.configured_DN,best.worst_FOV_SD90_px,best.worst_FOV_RMS90_px,recommended.partial_circle_enable); end
end
