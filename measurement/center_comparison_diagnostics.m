function q=center_comparison_diagnostics(own,full,common,motion,need,minz,mincov)
% Masks: candidate setting valid, candidate full-circle, shared full-circle,
% and valid grayscale motion. Report losses separately; no slope fitting.
assert(isequal(size(own),size(full),size(common),size(motion)),'Mask size mismatch');
a=logical(own); b=a&full; c=b&common; d=c&motion;
q=struct('available_frames',nnz(a),'full_frames',nnz(b),'common_full_frames',nnz(c),'comparison_frames',nnz(d), ...
 'lost_geometry_frames',numel(a)-nnz(a),'lost_partial_frames',nnz(a)-nnz(b), ...
 'lost_common_frames',nnz(b)-nnz(c),'lost_motion_frames',nnz(c)-nnz(d), ...
 'full_z',nnz(sum(b,2)>=need),'common_full_z',nnz(sum(c,2)>=need),'comparison_z',nnz(sum(d,2)>=need), ...
 'reason',"ok",'reasons',"");
bad=@(m) nnz(sum(m,2)>=need)<minz || mean(m(:))<mincov;
why=strings(0,1);
if bad(a), why(end+1)="geometry_insufficient"; end
if bad(b)&&nnz(a)>nnz(b), why(end+1)="partial_clipping"; end
if bad(c)&&nnz(b)>nnz(c), why(end+1)="common_support_loss"; end
if bad(d)&&nnz(c)>nnz(d), why(end+1)="motion_invalid"; end
if q.comparison_z<minz, why(end+1)="too_few_z"; end
if mean(d(:))<mincov, why(end+1)="low_frame_coverage"; end
if ~isempty(why), q.reason=why(1); q.reasons=strjoin(why,"; "); end
end
