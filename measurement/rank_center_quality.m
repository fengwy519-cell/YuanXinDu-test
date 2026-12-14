function a=rank_center_quality(source,c,out)
% V0.6.8.1 Outer-only ranking; common comparison coverage and partial validation separate.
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
c.center_quality=o; V=R{1}.variants; h=min(diff(sort(unique(V.delta_DN))));
assert(isfinite(h)&&h>0,'Need symmetric threshold triplets');
assert(o.min_frame_fraction>0&&o.min_frame_fraction<=1&&o.min_coverage>0&&o.min_coverage<=1&&o.min_z>=2,'Invalid quality settings');
assert(o.min_compared_fraction>0&&o.min_compared_fraction<=1&&o.min_fov_compared_fraction>0&&o.min_fov_compared_fraction<=1,'Invalid comparison fraction');
C=table(); J=[];
for j=1:height(V)
 lo=find(V.threshold_method==V.threshold_method(j)&V.delta_DN==V.delta_DN(j)-h);
 hi=find(V.threshold_method==V.threshold_method(j)&V.delta_DN==V.delta_DN(j)+h);
 if numel(lo)~=1||numel(hi)~=1, continue; end
 vv=[lo j hi]; bad=false;
 for s=1:numel(R)
  r=R{s}; assert(isequal(r.variants,V),'Inconsistent scan configurations');
  assert(r.config.nframe>=2&&numel(r.config.z_mm)>=o.min_z,'Insufficient acquisition');
  t=r.thresholds(:,:,vv); dl=t(:,:,2)-t(:,:,1); dh=t(:,:,3)-t(:,:,2);
  if any(~isfinite(t(:)))||any(abs(dl(:)-h)>1e-5|abs(dh(:)-h)>1e-5), bad=true; break; end
 end
 if bad, continue; end
 J(end+1,:)=vv; id=size(J,1);
 if V.threshold_method(j)=="fixed", dn=c.threshold_fixed_dn+V.delta_DN(j); else, dn=c.threshold_offset_dn+V.delta_DN(j); end
 C=[C;table(id,V.threshold_method(j),dn,h,'VariableNames',{'candidate','threshold_method','configured_DN','step_DN'})];
end
assert(~isempty(C),'No unclipped symmetric threshold triplet');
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
  vv=J(j,:); allgood=true(np,nz,nf); fullgood=allgood;
  for k=1:3
   ok=reshape(r.ok(:,:,:,vv(k)),np,nz,nf);
   u=reshape(r.centers(:,:,:,vv(k),:),np,nz,nf,2);
   ok=ok&all(isfinite(u),4);
   allgood=allgood&ok;
   fullgood=fullgood&ok&reshape(r.arc(:,:,:,vv(k)),np,nz,nf)==360;
  end
  allMasks{s,j}=allgood; fullMasks{s,j}=fullgood;
  for p=1:np
   g=reshape(allgood(p,:,:),nz,nf); f=reshape(fullgood(p,:,:),nz,nf);
   cov=mean(g(:)); n=nnz(sum(g,2)>=need); valid=n>=o.min_z&&cov>=o.min_coverage;
   D=[D;table(j,s,r.config.x_mm(1),r.reference.id(p),string(r.reference.type(p)),r.reference.u(p),r.reference.v(p), ...
    cov,mean(f(:)),mean(g(:)&~f(:)),n,valid,NaN,NaN,NaN,NaN,NaN,NaN,false, ...
    'VariableNames',{'candidate','fov','x_mm','id','type','u_ref','v_ref','coverage','full_coverage','partial_gain','valid_z','available','raw_SD_px','repeat_SD_px','threshold_D90_px','CQI_px','circle_RMS90_px','comparison_coverage','compared'})];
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
   U=reshape(r.centers(p,:,:,J(j,:),:),nz,nf,3,2);
   q=center_quality_metrics(U,mask,r.motion,need,o.min_z);
   row=D.candidate==j&D.fov==s&D.id==r.reference.id(p);
   D.raw_SD_px(row)=q.sd_raw; D.repeat_SD_px(row)=q.sd; D.threshold_D90_px(row)=q.dt; D.CQI_px(row)=q.cqi;
   D.comparison_coverage(row)=mean(mask(:)); D.compared(row)=q.valid&&mean(mask(:))>=o.min_coverage;
   for key={'available_frames','full_frames','common_full_frames','comparison_frames','lost_geometry_frames','lost_partial_frames','lost_common_frames','lost_motion_frames','full_z','common_full_z','comparison_z'}
    D.(key{1})(row)=diag.(key{1});
   end
   D.comparison_reason(row)=diag.reason; D.comparison_reasons(row)=diag.reasons;
   if ~D.compared(row)&&diag.reason=="ok", D.comparison_reason(row)="invalid_metric"; D.comparison_reasons(row)="invalid_metric"; end
   e=reshape(r.circle_rms(p,:,:,J(j,2)),nz,nf);
   D.circle_RMS90_px(row)=quality_p90(e(mask));
  end
 end
end
F=table(); C.CQI90_px=nan(nc,1); C.CQImax_px=nan(nc,1); C.CQI50_px=nan(nc,1);
C.worst_FOV_CQI90_px=nan(nc,1); C.repeat_SD90_px=nan(nc,1); C.raw_SD90_px=nan(nc,1); C.threshold_D90_px=nan(nc,1); C.circle_RMS90_px=nan(nc,1); C.compared_fraction=nan(nc,1); C.partial_gain=nan(nc,1); C.min_FOV_compared_fraction=nan(nc,1);
for j=1:nc
 t=D(D.candidate==j,:); g=t.compared; C.compared_fraction(j)=mean(g); C.eligible(j)=C.eligible(j)&&C.compared_fraction(j)+1e-12>=o.min_compared_fraction;
 C.CQI90_px(j)=quality_p90(t.CQI_px(g)); C.CQI50_px(j)=median(t.CQI_px(g),'omitnan');
 if any(g), C.CQImax_px(j)=max(t.CQI_px(g)); end
 C.repeat_SD90_px(j)=quality_p90(t.repeat_SD_px(g)); C.raw_SD90_px(j)=quality_p90(t.raw_SD_px(g)); C.threshold_D90_px(j)=quality_p90(t.threshold_D90_px(g)); C.circle_RMS90_px(j)=quality_p90(t.circle_RMS90_px(g)); C.partial_gain(j)=mean(t.partial_gain);
 f90=nan(ns,1); ffrac=nan(ns,1);
 for s=1:ns
  d=t(t.fov==s,:); v=d.compared; f90(s)=quality_p90(d.CQI_px(v)); ffrac(s)=mean(v);
  F=[F;table(j,s,d.x_mm(1),mean(d.available),mean(v),f90(s),quality_p90(d.repeat_SD_px(v)),quality_p90(d.threshold_D90_px(v)),mean(d.partial_gain), ...
   'VariableNames',{'candidate','fov','x_mm','available_fraction','compared_fraction','CQI90_px','repeat_SD90_px','threshold_D90_px','partial_gain'})];
 end
 C.min_FOV_compared_fraction(j)=min(ffrac);
 C.eligible(j)=C.eligible(j)&&all(ffrac+1e-12>=o.min_fov_compared_fraction)&&all(isfinite(f90));
 if all(isfinite(f90)), C.worst_FOV_CQI90_px(j)=max(f90); end
end
% Nonfinite scores sort last, never qualify. Coverage is a gate, not a reward for dropping data.
v=C.worst_FOV_CQI90_px; v(~isfinite(v))=Inf; u=C.CQI90_px; u(~isfinite(u))=Inf; w=C.CQImax_px; w(~isfinite(w))=Inf;
[~,ix]=sortrows([-double(C.eligible),v,u,w,-C.compared_fraction,-C.available_fraction],[1 2 3 4 5 6]);
C=C(ix,:); C.rank=(1:height(C))'; C=C(:,[width(C) 1:width(C)-1]); best=C(1,:);
recommended=[]; validation=table(); validationSummary=table();
partialStatus="not_run"; partialMessage=""; formalCoverage=table();
% Algorithm selection is independent of the later partial validation.
if best.eligible&&isfinite(best.CQI90_px)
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
   g=reshape(rr.ok(p,:,:,J(j,2)),nz,nf);
   ar=reshape(rr.arc(p,:,:,J(j,2)),nz,nf);
   uv=reshape(rr.centers(p,:,:,J(j,2),:),nz,nf,2);
   g=g&all(isfinite(uv),3);
   if ~recommended.partial_circle_enable, g=g&ar==360; end
   cov=mean(g(:)); nn=nnz(sum(g,2)>=need); available=cov>=o.min_coverage&&nn>=o.min_z;
   formalCoverage=[formalCoverage;table(s,rr.config.x_mm(1),rr.reference.id(p),cov,nn,available, ...
    'VariableNames',{'fov','x_mm','id','nominal_coverage','nominal_valid_z','nominal_available'})];
  end
 end
 if any(~formalCoverage.nominal_available), warning('Algorithm recommended, but some patterns need formal coverage review with partial setting as selected.'); end
end
overview=C(:,{'rank','threshold_method','configured_DN','available_fraction','compared_fraction','min_FOV_compared_fraction','worst_FOV_CQI90_px','CQI90_px','CQImax_px','repeat_SD90_px','threshold_D90_px','eligible','candidate'});
bp=D(D.candidate==best.candidate,:); bf=F(F.candidate==best.candidate,:); exclusions=bp(~bp.compared,:);
a=struct('output',out,'options',o,'overview',overview,'ranking',C,'pattern_details',D,'fov_details',F,'best_candidate',best,'recommended_cfg',recommended,'partial_validation',validation,'partial_summary',validationSummary,'partial_status',partialStatus,'partial_message',partialMessage,'formal_coverage',formalCoverage,'comparison_exclusions',exclusions,'motion_quality',M);
save(fullfile(out,'center_quality.mat'),'a','-v7.3');
writetable(overview,fullfile(out,'recommendation.csv')); writetable(bp,fullfile(out,'best_patterns.csv')); writetable(M,fullfile(out,'motion_quality.csv')); writetable(exclusions,fullfile(out,'comparison_exclusions.csv'));
if ~isempty(formalCoverage), writetable(formalCoverage,fullfile(out,'formal_coverage_preview.csv')); end
if c.export_excel
 xl=fullfile(out,'center_quality.xlsx');
 writetable(overview,xl,'Sheet','Recommendation'); writetable(bf,xl,'Sheet','BestFOVs'); writetable(bp,xl,'Sheet','BestPatterns'); writetable(C,xl,'Sheet','AllCandidates'); writetable(D,xl,'Sheet','AllPatterns'); writetable(M,xl,'Sheet','MotionQuality'); writetable(exclusions,xl,'Sheet','ComparisonExclusions');
 if ~isempty(formalCoverage), writetable(formalCoverage,xl,'Sheet','FormalCoveragePreview'); end
 stat=table(partialStatus,partialMessage,'VariableNames',{'status','message'}); writetable(stat,xl,'Sheet','PartialStatus');
 settings=table(o.min_compared_fraction,o.min_fov_compared_fraction,o.min_frame_fraction,o.min_z,o.min_coverage,'VariableNames',{'min_compared_fraction','min_fov_compared_fraction','min_frame_fraction','min_z','min_coverage'}); writetable(settings,xl,'Sheet','Settings');
 if ~isempty(validation), writetable(validation,xl,'Sheet','PartialTests'); writetable(validationSummary,xl,'Sheet','PartialSummary'); end
 guide={ ...
 'available_fraction','满足数据覆盖约束的Pattern比例（含部分圆，尚待验证）'; ...
 'compared_fraction','固定共同完整圆数据满足覆盖约束的Pattern比例'; ...
 'worst_FOV_CQI90_px','最差FOV的CQI P90（主指标）'; ...
 'CQI90_px','全部可比较Pattern的CQI P90'; ...
 'CQImax_px','最差Pattern CQI'; ...
 'repeat_SD90_px','同Z运动补偿后二维中心SD均方根，跨Pattern P90'; ...
 'raw_SD90_px','补偿前二维中心SD均方根，跨Pattern P90'; ...
 'threshold_D90_px','同一帧正负阈值扰动中心最大距离P90，再跨Pattern P90'; ...
 'circle_RMS90_px','完整圆径向拟合RMS的P90，几何诊断'; ...
 'eligible','全部Pattern满足初筛，且全局及单FOV共同完整圆比较比例达到设置值；不等于计量验收'; ...
 'min_FOV_compared_fraction','各FOV共同可比较Pattern比例的最小值'; ...
 'comparison_reason','首要不可比较原因：geometry_insufficient初筛不足；partial_clipping部分圆损失；common_support_loss跨候选公共帧损失；motion_invalid配准损失；too_few_z有效Z不足；low_frame_coverage覆盖不足；invalid_metric计算无效'; ...
 'comparison_reasons','全部检测到的不足原因（可同时存在）'; ...
 'lost_geometry_frames','三阈值共同识别失败帧数'; ...
 'lost_partial_frames','共同成功但至少一个阈值为部分圆的帧数'; ...
 'lost_common_frames','本候选完整圆与公共完整圆交集损失帧数'; ...
 'lost_motion_frames','公共完整圆因配准无效损失帧数'; ...
 'nominal_available','选定中心阈值、选定部分圆开关下的预估数据覆盖；非正式测量合格性'; ...
 'partial_gain','三阈值共同有效中至少一个为部分圆的帧占全部帧的比例'; ...
 'CQI_px','sqrt(repeat_SD_px^2+threshold_D90_px^2/3)，工程评价值非绝对误差'};
 writetable(cell2table(guide,'VariableNames',{'Field','Definition_CN'}),xl,'Sheet','Guide_CN');
end
plot_algorithm_selection(a,R);
disp(overview(1:min(10,height(overview)),:));
if isempty(recommended), warning('No qualified recommendation. Inspect coverage and motion quality.');
else, fprintf('Recommended Outer / %s / DN %.0f | CQI90 %.4f px | partial enabled %d\n',char(best.threshold_method),best.configured_DN,best.CQI90_px,recommended.partial_circle_enable); end
end
