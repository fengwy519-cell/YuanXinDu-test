function q=center_comparison_diagnostics(own,common,motion,need,minz,mincov)
assert(isequal(size(own),size(common),size(motion)),'Mask size mismatch');
a=logical(own); b=a&common; d=b&motion;
q=struct('available_frames',nnz(a),'common_full_frames',nnz(b),'comparison_frames',nnz(d), ...
 'lost_geometry_frames',numel(a)-nnz(a),'lost_common_frames',nnz(a)-nnz(b),'lost_motion_frames',nnz(b)-nnz(d), ...
 'own_z',nnz(sum(a,2)>=need),'common_full_z',nnz(sum(b,2)>=need),'comparison_z',nnz(sum(d,2)>=need),'reason',"ok",'reasons',"");
bad=@(m) nnz(sum(m,2)>=need)<minz || mean(m(:))<mincov;
why=strings(0,1);
if bad(a), why(end+1)="geometry_insufficient"; end
if bad(b)&&nnz(a)>nnz(b), why(end+1)="common_support_loss"; end
if bad(d)&&nnz(b)>nnz(d), why(end+1)="motion_invalid"; end
if q.comparison_z<minz, why(end+1)="too_few_z"; end
if mean(d(:))<mincov, why(end+1)="low_frame_coverage"; end
if ~isempty(why), q.reason=why(1); q.reasons=strjoin(why,"; "); end
end
