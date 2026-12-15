function [P,F,S]=evaluate_selected_field_quality(R,j,c,partial_enabled)
% Selected threshold only. No other candidate or common ranking mask is used.
% Partial frames are included only after independent validation passed.
% SD and RMS use identical selected-candidate frames and valid Z groups.
o=c.center_quality; P=table(); F=table();
for f=1:numel(R)
 r=R{f}; nz=numel(r.config.z_mm); nf=r.config.nframe;
 need=max(2,ceil(o.min_frame_fraction*nf));
 actual=reshape(r.thresholds(:,:,j),nz,nf);
 thresholdOK=isfinite(actual)&actual>0&actual<65535;
 motionOK=logical(r.motion_ok)&all(isfinite(r.motion),3);
 for p=1:height(r.reference)
  U=reshape(r.centers(p,:,:,j,:),nz,nf,2);
  E=reshape(r.circle_rms(p,:,:,j),nz,nf);
  arc=reshape(r.arc(p,:,:,j),nz,nf);
  recognized=reshape(r.ok(p,:,:,j),nz,nf)&all(isfinite(U),3)&isfinite(E)&thresholdOK;
  full=recognized&arc==360;
  partial=recognized&arc>max(240,c.partial_min_arc_deg)&arc<360;
  own=full;
  if partial_enabled, own=own|partial; end
  mask=own&motionOK;
  zgood=sum(mask,2)>=need;
  used=mask&zgood;
  q=center_repeatability_metrics(U,E,mask,r.motion,need,o.min_z);
  geomcov=mean(own(:)); cov=mean(mask(:)); nzgood=nnz(zgood);
  valid=q.valid&&cov>=o.min_coverage;
  reasons=strings(0,1);
  insufficient=@(m) nnz(sum(m,2)>=need)<o.min_z||mean(m(:))<o.min_coverage;
  if insufficient(recognized), reasons(end+1)="recognition_insufficient"; end
  if ~partial_enabled&&insufficient(own)&&any(partial(:)), reasons(end+1)="partial_disabled"; end
  if insufficient(mask)&&nnz(own)>nnz(mask), reasons(end+1)="motion_invalid"; end
  if nzgood<o.min_z, reasons(end+1)="too_few_z"; end
  if cov<o.min_coverage, reasons(end+1)="low_frame_coverage"; end
  if ~valid&&isempty(reasons), reasons(end+1)="invalid_metric"; end
  reason="ok"; detail="";
  if ~valid, reason=reasons(1); detail=strjoin(reasons,"; "); end
  if ~valid, q.sd=NaN; q.sd_raw=NaN; q.rms90=NaN; end
  P=[P;table(f,r.config.x_mm(1),r.reference.id(p),string(r.reference.type(p)),r.reference.u(p),r.reference.v(p), ...
    numel(own),nnz(recognized),nnz(full),nnz(partial),nnz(own),nnz(own&~motionOK),nnz(mask),nnz(used),nnz(used&partial), ...
    geomcov,cov,mean(used(:)),nzgood,q.sd_raw,q.sd,q.rms90,valid,reason,detail, ...
    'VariableNames',{'fov','x_mm','id','type','u_ref','v_ref','total_frames','recognized_frames','full_frames','partial_frames','geometry_frames','lost_motion_frames','eligible_frames','used_frames','used_partial_frames','geometry_coverage','metric_coverage','used_coverage','valid_z','raw_SD_px','repeat_SD_px','circle_RMS90_px','valid','reason','reasons'})];
 end
 t=P(P.fov==f,:); g=t.valid;
 F=[F;table(f,r.config.x_mm(1),height(t),nnz(g),mean(g),sum(t.geometry_frames)/sum(t.total_frames),sum(t.eligible_frames)/sum(t.total_frames), ...
   sum(t.used_partial_frames(g)),quality_p90(t.repeat_SD_px(g)),quality_p90(t.circle_RMS90_px(g)), ...
   'VariableNames',{'fov','x_mm','n_patterns','n_valid','valid_fraction','geometry_coverage','metric_coverage','used_partial_frames','repeat_SD90_px','circle_RMS90_px'})];
end
g=P.valid;
S=table(height(P),nnz(g),mean(g),sum(P.geometry_frames)/sum(P.total_frames),sum(P.eligible_frames)/sum(P.total_frames),sum(P.used_partial_frames(g)), ...
 quality_p90(P.repeat_SD_px(g)),quality_p90(P.circle_RMS90_px(g)),logical(partial_enabled), ...
 'VariableNames',{'n_patterns','n_valid','valid_fraction','geometry_coverage','metric_coverage','used_partial_frames','repeat_SD90_px','circle_RMS90_px','partial_enabled'});
end
