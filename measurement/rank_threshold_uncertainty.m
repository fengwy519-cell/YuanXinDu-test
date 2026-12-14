function a=rank_threshold_uncertainty(source,opt,out_override,acquisition_cfg)
% V0.6.6: streamlined uncertainty-based ranking; saved studies only.
% source: study struct, MAT path, or cell array of studies/paths (multi-FOV).
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1||isempty(source)
 [f,p]=uigetfile('*.mat','Select threshold_study.mat'); if isequal(f,0), a=[]; return; end
 source=fullfile(p,f);
end
if nargin<2||isempty(opt), opt=struct(); end
if ~iscell(source), source={source}; end
R=cell(size(source)); roots=cell(size(source));
for s=1:numel(source)
 if isstruct(source{s}), R{s}=source{s}; roots{s}=R{s}.output;
 else, b=load(source{s},'r'); R{s}=b.r; roots{s}=fileparts(char(source{s})); end
end
c=R{1}.config; V=R{1}.variants;
d=struct('step_dn',[],'min_frame_fraction',.8,'min_z',c.refine.min_z, ...
 'min_common_fraction',.75,'min_pattern_fraction',1,'target_U_proxy_mrad',c.target_U_mrad);
for key=fieldnames(d)', if ~isfield(opt,key{1}), opt.(key{1})=d.(key{1}); end; end
if isempty(opt.step_dn)
 dd=diff(sort(unique(V.delta_DN))); assert(~isempty(dd),'Need threshold offsets'); opt.step_dn=min(dd);
end
h=opt.step_dn;
assert(isscalar(h)&&isfinite(h)&&h>0,'Invalid step_dn');
assert(opt.min_frame_fraction>0&&opt.min_frame_fraction<=1&&opt.min_common_fraction>=0&&opt.min_common_fraction<=1&&opt.min_pattern_fraction>0&&opt.min_pattern_fraction<=1,'Invalid fraction');
assert(opt.min_z>=3&&opt.min_z==fix(opt.min_z),'Invalid min_z');
assert(isfinite(opt.target_U_proxy_mrad)&&opt.target_U_proxy_mrad>0,'Invalid engineering target');
for s=1:numel(R)
 r=R{s}; a0=r.config;
 assert(isequal(r.variants,V),'Multi-FOV studies must use identical variants and order');
 for key={'threshold_method','threshold_offset_dn','threshold_fixed_dn','threshold_hist_bins','denoise_median_size','pixel_um','R','mask_radius_ratio','mask_circle_rms_px','mask_min_circularity','max_shift_px'}
  k=key{1}; assert(isequal(a0.(k),c.(k)),'Multi-FOV config mismatch: %s',k);
 end
 assert(numel(unique(a0.z_mm))==numel(a0.z_mm)&&numel(a0.z_mm)>=opt.min_z&&a0.nframe>=2,'Invalid Z/frame configuration');
end
assert(numel(unique(roots))==numel(roots),'Duplicate study output paths');
N=sum(cellfun(@(r)height(r.reference),R)); assert(N>0,'No reference patterns');
D=table(); S=table(); FOV=table(); candidate=0; methods=["outer","binary"];
for j=1:height(V)
 lo=find(V.threshold_method==V.threshold_method(j)&abs(V.delta_DN-(V.delta_DN(j)-h))<1e-8);
 hi=find(V.threshold_method==V.threshold_method(j)&abs(V.delta_DN-(V.delta_DN(j)+h))<1e-8);
 if numel(lo)~=1||numel(hi)~=1, continue; end
 vv=[lo j hi]; clipped=false;
 for s=1:numel(R)
  r=R{s}; t=r.thresholds(:,:,vv); dl=t(:,:,2)-t(:,:,1); dh=t(:,:,3)-t(:,:,2);
  if any(~isfinite(t(:)))||any(abs(dl(:)-h)>1e-5|abs(dh(:)-h)>1e-5), clipped=true; break; end
 end
 if clipped, continue; end
 for m=1:2
  candidate=candidate+1;
  for s=1:numel(R)
   r=R{s}; cfg=r.config; P=r.reference; z=cfg.z_mm(:); nz=numel(z); nf=cfg.nframe; o=opt; o.min_frames=max(2,ceil(opt.min_frame_fraction*nf));
   for p=1:height(P)
    Q=reshape(r.centers(p,:,:,vv,m,:),nz,nf,3,2); good=reshape(r.ok(p,:,:,vv,m),nz,nf,3);
    q=estimate_threshold_uncertainty(z,Q,good,cfg,o);
    % Circle RMS: matched central-threshold pages only, qualifying Z only.
    circle90=NaN; centerDelta90=NaN;
    support=all(good,3); support=support & (sum(support,2)>=o.min_frames);
    if q.valid
     if m==1, er=reshape(r.circle_rms(p,:,:,j,m),nz,nf); circle90=pct90(er(support)); end
     ua=reshape(r.centers(p,:,:,j,1,:),nz,nf,2); ub=reshape(r.centers(p,:,:,j,2,:),nz,nf,2);
     paired=support&reshape(r.ok(p,:,:,j,1),nz,nf)&reshape(r.ok(p,:,:,j,2),nz,nf);
     ds=hypot(ua(:,:,1)-ub(:,:,1),ua(:,:,2)-ub(:,:,2)); centerDelta90=pct90(ds(paired));
    end
    D=[D;table(candidate,s,P.id(p),string(P.type(p)),q.valid,q.reason,q.n_z,q.coverage,q.center_sd_px(1),q.center_sd_px(2),q.center_u_px(1),q.center_u_px(2),q.u_repeat(1),q.u_repeat(2),q.u_fit(1),q.u_fit(2),q.u_extra(1),q.u_extra(2),q.u_threshold(1),q.u_threshold(2),q.u_total(1),q.u_total(2),q.U_proxy,q.theta(1),q.theta(2),q.max_delta_mrad,q.fit_rms_px(1),q.fit_rms_px(2),max(q.center_sd_px),max(q.fit_rms_px),circle90,centerDelta90, ...
     'VariableNames',{'candidate','study_id','id','type','valid','reason','common_z','coverage','sd_u_px','sd_v_px','u_mean_u_px','u_mean_v_px','u_repeat_x','u_repeat_y','u_fit_x','u_fit_y','u_extra_x','u_extra_y','u_threshold_x','u_threshold_y','u_total_x','u_total_y','U_proxy_mrad','tx','ty','max_delta_mrad','rms_u_px','rms_v_px','repeat_SD_px','fit_RMS_px','circle_RMS90_px','outer_binary_delta90_px'})];
   end
  end
  t=D(D.candidate==candidate,:); v=t.valid&isfinite(t.U_proxy_mrad); n=nnz(v);
  p50=Inf; p90=Inf; worst=Inf;
  if n>0
   u=sort(t.U_proxy_mrad(v)); p50=median(u);
   % Nearest-rank P90: intentionally equals worst for <10 patterns.
   p90=u(max(1,ceil(.9*n))); worst=u(end);
  end
  frac=n/N; eligible=frac>=opt.min_pattern_fraction;
  % FOV-level summaries prevent a densely populated central FOV hiding edges.
  for ss=1:numel(R)
   f=t(t.study_id==ss,:); g=f.valid&isfinite(f.U_proxy_mrad); ng=nnz(g); ff=ng/height(f);
   u90=pct90(f.U_proxy_mrad(g)); uMax=max([f.U_proxy_mrad(g);-Inf]); if ng==0, u90=Inf; uMax=Inf; end
   FOV=[FOV;table(candidate,ss,R{ss}.config.x_mm(1),height(f),ng,ff,u90,uMax,pct90(f.repeat_SD_px(g)),pct90(f.fit_RMS_px(g)),pct90(f.circle_RMS90_px(g)), ...
    'VariableNames',{'candidate','study_id','x_mm','n_patterns','n_valid','valid_fraction','U90_mrad','Umax_mrad','repeat_SD90_px','fit_RMS90_px','circle_RMS90_px'})];
  end
  f=FOV(FOV.candidate==candidate,:); worstFov=max(f.U90_mrad); eligible=eligible&&all(f.valid_fraction>=opt.min_pattern_fraction);
  sd90=pct90(t.repeat_SD_px(v)); rms90=pct90(t.fit_RMS_px(v)); circ90=pct90(t.circle_RMS90_px(v));
  hit=nnz(v&t.U_proxy_mrad<=opt.target_U_proxy_mrad)/N;
  if V.threshold_method(j)=="fixed", dn=c.threshold_fixed_dn+V.delta_DN(j); else, dn=c.threshold_offset_dn+V.delta_DN(j); end
  S=[S;table(candidate,methods(m),V.threshold_method(j),dn,h,n,N,frac,p90,worst,p50,hit,eligible,min(t.coverage),worstFov,sd90,rms90,circ90, ...
   'VariableNames',{'candidate','center_method','threshold_method','configured_DN','step_DN','n_valid','n_patterns','valid_fraction','U90_mrad','Umax_mrad','Umedian_mrad','target_fraction','eligible','min_coverage','worst_FOV_U90_mrad','repeat_SD90_px','fit_RMS90_px','circle_RMS90_px'})];
 end
end
assert(~isempty(S),'No valid symmetric threshold triplet; adjust step_dn or scan range');
% Never reward a candidate for dropping hard patterns: coverage first.
% For equal coverage rank by U90 then maximum, median and frame coverage.
[~,ix]=sortrows([-double(S.eligible),-S.valid_fraction,S.worst_FOV_U90_mrad,S.U90_mrad,S.Umax_mrad,S.Umedian_mrad,-S.min_coverage],[1 2 3 4 5 6 7]);
S=S(ix,:); S.rank=(1:height(S))'; S=S(:,[width(S),1:width(S)-1]); best=S(1,:);
recommended=[];
if best.eligible&&isfinite(best.U90_mrad)
 if nargin>=4&&~isempty(acquisition_cfg), recommended=acquisition_cfg; else, recommended=c; end
 recommended.method=char(best.center_method); recommended.threshold_method=char(best.threshold_method);
 if best.threshold_method=="fixed", recommended.threshold_fixed_dn=best.configured_DN; else, recommended.threshold_offset_dn=best.configured_DN; end
end
if nargin>=3&&~isempty(out_override), out=char(out_override); assert(isfolder(out)&&~isfile(fullfile(out,'uncertainty_ranking.mat')),'Output exists with results');
else, stem=fullfile(roots{1},['Uncertainty_' datestr(now,'yyyymmdd_HHMMSS')]); out=stem; k=1; while isfolder(out), out=sprintf('%s_%02d',stem,k); k=k+1; end; mkdir(out); end
% Compact first sheet, detailed audit trail separate.
overview=S(:,{'rank','center_method','threshold_method','configured_DN','valid_fraction','worst_FOV_U90_mrad','U90_mrad','Umax_mrad','repeat_SD90_px','fit_RMS90_px','eligible','candidate'});
bestDetails=D(D.candidate==best.candidate,:); bestFOV=FOV(FOV.candidate==best.candidate,:);
sources=table((1:numel(R))',string(roots(:)),cellfun(@(r)height(r.reference),R(:)),'VariableNames',{'study_id','source_output','n_patterns'});
a=struct('output',out,'options',opt,'overview',overview,'ranking',S,'pattern_details',D,'fov_details',FOV,'best_fov',bestFOV,'best_candidate',best,'recommended_cfg',recommended,'sources',sources);
save(fullfile(out,'uncertainty_ranking.mat'),'a','-v7.3');
writetable(overview,fullfile(out,'recommendation.csv')); writetable(D,fullfile(out,'pattern_details.csv'));
doExcel=c.export_excel; if nargin>=4&&~isempty(acquisition_cfg), doExcel=acquisition_cfg.export_excel; end
if doExcel
 xl=fullfile(out,'uncertainty_ranking.xlsx'); writetable(overview,xl,'Sheet','Recommendation');
 writetable(bestFOV,xl,'Sheet','BestFOVs'); writetable(bestDetails,xl,'Sheet','BestPatterns'); writetable(FOV,xl,'Sheet','AllFOVs'); writetable(S,xl,'Sheet','AllCandidates'); writetable(D,xl,'Sheet','AllPatterns'); writetable(sources,xl,'Sheet','Sources');
 guide={ ...
 'worst_FOV_U90_mrad','最差视场P90','各FOV的U90取最大，主排名指标，防止中心FOV点数多掩盖边缘。'; ...
 'repeat_SD90_px','定位重复性P90','各Pattern中心阈值U/V重复性SD均方根的较大者，再取最近秩P90。'; ...
 'fit_RMS90_px','跨Z残差P90','各Pattern中心阈值U/V跨Z RMS的较大者，再取最近秩P90。'; ...
 'circle_RMS90_px','外圆质量P90','Outer共同有效Z/帧中心阈值单帧圆残差P90；汇总再跨Pattern取P90；Binary为NaN。'; ...
 'outer_binary_delta90_px','两算法中心差P90','共同有效Z内同帧Outer/Binary中心距离P90，仅诊断，不作为真值误差。'; ...
 'valid_fraction','可计算Pattern比例','固定测试集合中满足共同帧、共同Z和覆盖条件的比例。'; ...
 'U90_mrad','90%分位评价值','可计算Pattern的U_proxy最近秩90%分位；少于10个时等于最大值。'; ...
 'Umax_mrad','最差Pattern评价值','可计算Pattern的最大U_proxy。'; ...
 'target_fraction','目标达标比例','固定测试集合中U_proxy不超过工程参考目标的比例。仅辅助，不是推荐硬门限。'; ...
 'eligible','推荐资格','可计算比例达到min_pattern_fraction；默认全部。'; ...
 'configured_DN','最终阈值配置','自动模式为偏置DN，fixed为绝对DN。'; ...
 'U_proxy_mrad','单Pattern综合评价值','2*sqrt(u_total_x^2+u_total_y^2)，非完整测量U或二维95%覆盖区。'; ...
 'sd_u/v_px','单帧重复性','中心阈值共同有效Z的帧间SD均方根，传感器坐标。'; ...
 'u_mean_u/v_px','均值重复性','各有效Z的SD/sqrt(n)均方根，独立帧假设。'; ...
 'u_repeat_x/y','定位重复性传播','均值方差按OLS斜率权重传播，单位mrad，k=1。'; ...
 'u_fit_x/y','普通残差斜率标准误','诊断项，不再次与u_repeat相加。'; ...
 'u_extra_x/y','额外跨Z残差分量','残差方差减预期帧均值噪声残差贡献，负值截为0，再传播到斜率。'; ...
 'u_threshold_x/y','阈值敏感性分量','邻阈值最大单方向倾角变化/sqrt(3)，假定矩形边界模型。'; ...
 'u_total_x/y','方向合成标准评价值','重复性、额外残差、阈值分量平方和开根号。'; ...
 'max_delta_mrad','最大二维阈值扰动','两邻阈值与中心阈值的二维角差最大值。'; ...
 'coverage','共同有效帧比例','三阈值同帧成功数/全部采集帧。'; ...
 'reason','有效性原因','ok / too_few_z / low_coverage / invalid。'};
 writetable(cell2table(guide,'VariableNames',{'Field','Name_CN','Definition_CN'}),xl,'Sheet','Guide_CN');
 keys=fieldnames(opt); vals=cellfun(@(k)opt.(k),keys); writetable(table(keys,vals,'VariableNames',{'Parameter','Value'}),xl,'Sheet','Settings');
end
disp(overview(1:min(10,height(overview)),:));
if isempty(recommended), warning('No candidate has required pattern coverage; no automatic recommendation.');
else, fprintf('Recommended %s / %s / DN %.0f; U90 %.4f mrad, Umax %.4f mrad\n',char(best.center_method),char(best.threshold_method),best.configured_DN,best.U90_mrad,best.Umax_mrad); end
fprintf('Uncertainty ranking output: %s\n',out);
end

function v=pct90(x)
x=sort(x(isfinite(x))); if isempty(x), v=NaN; else, v=x(max(1,ceil(.9*numel(x)))); end
end
