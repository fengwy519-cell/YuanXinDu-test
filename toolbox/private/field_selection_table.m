function A=field_selection_table(r)
T=r.overlap_observations; M=r.report.sensitivity; P=r.report.points; W=r.report.worst;
A=T(:,{'obs','fov','id','x','y','group','ok','reason','infield','clearance_mm','rms_u','rms_v','nz','tx_corrected','ty_corrected'});
A.in_result=ismember(T.obs,P.obs);
A.max_pair=ismember(T.obs,W.obs);
A.pair_ids=strings(height(T),1); A.bias_used=false(height(T),1);
A.status=repmat("重合去重",height(T),1);
A.status(~T.infield)="范围外"; A.status(~T.ok)="单场未通过";
A.status(A.in_result)="采用";
for i=1:height(M)
 k=ismember(T.obs,[M.obs_a(i) M.obs_b(i)]);
 A.pair_ids(k)=strtrim(A.pair_ids(k)+" "+string(M.match_id(i)));
 if M.usable(i), A.bias_used(k)=true; end
end
assert(nnz(A.in_result)==height(P)&&nnz(A.max_pair)==2,'Observation IDs inconsistent');
end
