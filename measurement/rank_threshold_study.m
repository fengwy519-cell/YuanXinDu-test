function a=rank_threshold_study(source,opt)
% Rank threshold plateaus from saved threshold_study.mat, no image reads.
% Equal symmetric DN step for all eligible centers; fixed reference IDs.
% Engineering robustness, not accuracy or metrological acceptance.
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1||isempty(source)
 [f,p]=uigetfile('*.mat','Select threshold_study.mat'); if isequal(f,0), a=[]; return; end
 source=fullfile(p,f);
end
if isstruct(source), r=source; root=r.output; else, s=load(source,'r'); r=s.r; root=fileparts(char(source)); end
if nargin<2, opt=struct(); end
c=r.config; V=r.variants; P=r.reference; U=r.centers; O=r.ok; z=c.z_mm(:); nz=numel(z); nf=c.nframe; np=height(P);
d=struct('step_dn',[],'min_frames',ceil(.8*nf),'min_z',c.refine.min_z,'min_common_fraction',.75, ...
 'max_local_tilt_mrad',.10,'max_rms_px',c.refine.max_resid_px,'max_sd_px',c.refine.max_frame_sd_px, ...
 'max_residual_U_mrad',c.refine.max_residual_U_mrad,'min_pass_fraction',1);
for k=fieldnames(d)', if ~isfield(opt,k{1}), opt.(k{1})=d.(k{1}); end; end
if isempty(opt.step_dn)
 dd=diff(sort(unique(V.delta_DN))); assert(~isempty(dd),'Need at least three tested offsets'); opt.step_dn=min(dd);
end
h=opt.step_dn; assert(isscalar(h)&&isfinite(h)&&h>0,'Invalid symmetric step');
assert(opt.min_frames>=2&&opt.min_frames<=nf&&opt.min_z>=3&&opt.min_z<=nz,'Invalid frame/Z limits');
assert(opt.min_common_fraction>=0&&opt.min_common_fraction<=1&&opt.min_pass_fraction>0&&opt.min_pass_fraction<=1,'Invalid fraction gates');
assert(opt.max_local_tilt_mrad>0&&opt.max_rms_px>0&&opt.max_sd_px>0&&opt.max_residual_U_mrad>0,'Invalid QC limits');
D=table(); S=table(); methods=["outer","binary"]; candidate=0;
for j=1:height(V)
 lo=find(V.threshold_method==V.threshold_method(j)&abs(V.delta_DN-(V.delta_DN(j)-h))<1e-8);
 hi=find(V.threshold_method==V.threshold_method(j)&abs(V.delta_DN-(V.delta_DN(j)+h))<1e-8);
 if numel(lo)~=1||numel(hi)~=1, continue; end
 vv=[lo,j,hi];
 % Clipped thresholds are not a valid symmetric perturbation.
 if isfield(r,'thresholds')
  tl=r.thresholds(:,:,lo); tc=r.thresholds(:,:,j); tr=r.thresholds(:,:,hi);
  if any(abs(tc(:)-tl(:)-h)>1e-5|abs(tr(:)-tc(:)-h)>1e-5), continue; end
 end
 for m=1:2
  candidate=candidate+1;
  for p=1:np
   Q=nan(nz,nf,3,2); good=false(nz,nf,3);
   for k=1:3
    Q(:,:,k,:)=reshape(U(p,:,:,vv(k),m,:),nz,nf,1,2);
    good(:,:,k)=reshape(O(p,:,:,vv(k),m),nz,nf)&all(isfinite(reshape(Q(:,:,k,:),nz,nf,2)),3);
   end
   both=all(good,3); nn=sum(both,2); use=nn>=opt.min_frames;
   means=nan(nz,3,2); sd=means;
   for iz=find(use)'
    for k=1:3
     b=reshape(Q(iz,:,k,:),nf,2); b=b(both(iz,:),:);
     means(iz,k,:)=reshape(mean(b,1),1,1,2);
     sd(iz,k,:)=reshape(std(b,0,1),1,1,2);
    end
   end
   n=nnz(use); coverage=mean(both(:)); fractions=reshape(mean(mean(good,1),2),1,3);
   sensitivity=NaN; sx=NaN; sy=NaN; rr=NaN; ss=NaN; uu=NaN; tx=NaN; ty=NaN;
   if n>=opt.min_z
    aa=z(use); A=[ones(n,1),aa]; theta=nan(3,2); rms=theta; unc=theta;
    for k=1:3
     xy=reshape(means(use,k,:),n,2); B=A\xy; E=xy-A*B;
     theta(k,:)=(1000*atan(c.pixel_um/1000*c.R*B(2,:)'))';
     rms(k,:)=sqrt(mean(E.^2,1));
     unc(k,:)=2*c.pixel_um*sqrt(sum((E*c.R').^2,1)/(n-2)/sum((aa-mean(aa)).^2));
    end
    tx=theta(2,1); ty=theta(2,2);
    delta=theta([1 3],:)-theta(2,:);
    sensitivity=max(hypot(delta(:,1),delta(:,2))); sx=max(abs(delta(:,1))); sy=max(abs(delta(:,2)));
    rr=max(rms(:)); ss=max(reshape(sd(use,:,:),[],1)); uu=max(unc(:));
   end
   pass=n>=opt.min_z&&coverage>=opt.min_common_fraction&&sensitivity<=opt.max_local_tilt_mrad&&rr<=opt.max_rms_px&&ss<=opt.max_sd_px&&uu<=opt.max_residual_U_mrad;
   reason="ok";
   if n<opt.min_z, reason="too_few_common_z";
   elseif coverage<opt.min_common_fraction, reason="common_coverage";
   elseif rr>opt.max_rms_px, reason="rms";
   elseif ss>opt.max_sd_px, reason="frame_sd";
   elseif uu>opt.max_residual_U_mrad, reason="residual_U";
   elseif sensitivity>opt.max_local_tilt_mrad, reason="threshold_sensitive";
   elseif ~pass, reason="invalid"; end
   D=[D;table(candidate,P.id(p),string(P.type(p)),methods(m),V.threshold_method(j),V.delta_DN(j),h,n,coverage,min(fractions),tx,ty,sx,sy,sensitivity,rr,ss,uu,pass,reason,'VariableNames',{'candidate','id','type','center_method','threshold_method','delta_DN','step_DN','common_z','common_frame_fraction','worst_valid_fraction','tx','ty','local_dx_mrad','local_dy_mrad','local_dtheta_mrad','worst_rms_px','worst_sd_px','worst_residual_U_mrad','pass','reason'})];
  end
  t=D(D.candidate==candidate,:); valid=all(isfinite(t.local_dtheta_mrad)); frac=mean(t.pass); gate=valid&&frac>=opt.min_pass_fraction;
  sens=Inf; med=Inf; rms=Inf; sd0=Inf; unc0=Inf;
  if valid, sens=max(t.local_dtheta_mrad); med=median(t.local_dtheta_mrad); rms=max(t.worst_rms_px); sd0=max(t.worst_sd_px); unc0=max(t.worst_residual_U_mrad); end
  if V.threshold_method(j)=="fixed", final_dn=c.threshold_fixed_dn+V.delta_DN(j); else, final_dn=c.threshold_offset_dn+V.delta_DN(j); end
  S=[S;table(candidate,methods(m),V.threshold_method(j),V.delta_DN(j),final_dn,h,np,nnz(t.pass),frac,min(t.common_z),min(t.common_frame_fraction),sens,med,rms,sd0,unc0,gate,'VariableNames',{'candidate','center_method','threshold_method','delta_DN','configured_DN','step_DN','n_patterns','n_pass','pass_fraction','min_common_z','min_common_frame_fraction','worst_local_tilt_mrad','median_local_tilt_mrad','worst_rms_px','worst_sd_px','worst_residual_U_mrad','qualified'})];
 end
end
assert(~isempty(S),'No symmetric unclipped triplets at selected step; adjust opt.step_dn or scan offsets');
% Deterministic lexicographic ordering: qualification, pass fraction,
% worst local sensitivity, coverage, residual, repeatability.
[~,ix]=sortrows([-double(S.qualified),-S.pass_fraction,S.worst_local_tilt_mrad,-S.min_common_frame_fraction,S.worst_rms_px,S.worst_sd_px],[1 2 3 4 5 6]);
S=S(ix,:); S.rank=(1:height(S))'; S=S(:,[width(S),1:width(S)-1]);
recommended=[]; best=S(1,:);
if best.qualified
 recommended=c; recommended.method=char(best.center_method); recommended.threshold_method=char(best.threshold_method);
 if best.threshold_method=="fixed", recommended.threshold_fixed_dn=best.configured_DN;
 else, recommended.threshold_offset_dn=best.configured_DN; end
end
stem=fullfile(root,['Ranking_' datestr(now,'yyyymmdd_HHMMSS')]); out=stem; k=1; while isfolder(out), out=sprintf('%s_%02d',stem,k); k=k+1; end; mkdir(out);
a=struct('output',out,'options',opt,'ranking',S,'pattern_details',D,'best_candidate',best,'recommended_cfg',recommended);
save(fullfile(out,'ranking.mat'),'a');
writetable(S,fullfile(out,'ranking.csv')); writetable(D,fullfile(out,'pattern_details.csv'));
if c.export_excel
 xl=fullfile(out,'ranking.xlsx'); writetable(S,xl,'Sheet','Ranking'); writetable(D,xl,'Sheet','PatternDetails');
 write_threshold_cn_guide(xl,'ranking',opt);
end
disp(S(:,{'rank','center_method','threshold_method','configured_DN','pass_fraction','worst_local_tilt_mrad','worst_rms_px','qualified'}));
if isempty(recommended), warning('No candidate passed ranking gates; best_candidate is exploratory only.');
else, fprintf('Recommended candidate: %s / %s / configured DN %.0f\n',char(best.center_method),char(best.threshold_method),best.configured_DN); end
fprintf('Ranking output: %s\n',out);
end
