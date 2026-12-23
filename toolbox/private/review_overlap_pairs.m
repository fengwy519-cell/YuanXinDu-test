function M=review_overlap_pairs(M,c)
% Audit each omission on the original support. Never infer an exclusion from the gate.
M.original_support=M.sufficient;
M.omit_shape_mrad=nan(height(M),1); M.omit_n=zeros(height(M),1);
M.omit_gate_ok=false(height(M),1);
M.excluded=false(height(M),1); M.exclude_point=M.excluded;
M.reason=strings(height(M),1);
need=max(c.cross.min_matches_per_edge,c.bias.min_pairs_per_edge);
for i=find(M.original_support)'
 k=M.original_support & M.edge==M.edge(i); k(i)=false;
 M.omit_n(i)=nnz(k);
 if nnz(k)<2, continue; end
 s=calc_relative_theta(table(M.dtx(k),M.dty(k),'VariableNames',{'tx','ty'}));
 M.omit_shape_mrad(i)=s.xy;
 M.omit_gate_ok(i)=nnz(k)>=need && s.xy<=c.bias.max_shape_rel_mrad && ...
  all(M.support_shift_mrad(k)<=c.max_support_shift_mrad);
end
end
