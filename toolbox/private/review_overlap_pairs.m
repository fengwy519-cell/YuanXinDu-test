function [M,D]=review_overlap_pairs(M,D,T,c)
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
if ~isfield(c,'exclude_key')||isempty(c.exclude_key), return; end
key=c.exclude_key;
assert(isequal(size(key),[1 4]),'Provide [fov_a id_a fov_b id_b] for one pair');
i=find(ismember([M.fov_a M.id_a M.fov_b M.id_b],key,'rows'));
assert(isscalar(i)&&M.original_support(i)&&M.omit_n(i)>=need,'Pair missing or insufficient remaining support');
assert(isscalar(string(c.exclude_reason))&&strlength(strtrim(string(c.exclude_reason)))>0,'Record the evidence for exclusion');
M.excluded(i)=true; M.sufficient(i)=false; M.reason(i)=string(c.exclude_reason);
if c.exclude_point
 members=T.group==T.group(M.obs_a(i));
 assert(nnz(members)==2&&members(M.obs_b(i)),'Ambiguous group: check spatial correspondence');
 D(D.group==T.group(M.obs_a(i)),:)=[];
 assert(height(D)>=2,'Too few points left');
 M.exclude_point(i)=true;
end
end
