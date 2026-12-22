function [M,D,T]=apply_pattern_review(M,D,T,A)
% Preserve all original QC gates and pre-existing pair exclusions.
assert(isequaln(A(:,{'obs','fov','id','group','u_ref','v_ref','tx','ty'}), ...
 T(:,{'obs','fov','id','group','u_ref','v_ref','tx','ty'})),'图案与复核记录不一致');
keep=A.include;
assert(islogical(keep)&&islogical(A.block_bias)&&nnz(keep)>=2,'至少保留两个测量点');
assert(all(T.ok(keep)&T.infield(keep)&~T.group_conflict(keep))&& ...
 all(ismember(T.group(keep),D.group)),'不可启用质量未通过、范围外或先前排除的点');
assert(numel(unique(T.group(keep)))==nnz(keep),'每个物理位置最多采用一个观测');
changed=(keep~=T.selected & ismember(T.group,D.group)) | A.block_bias | (A.original~=keep);
assert(all(strlength(strtrim(A.note(changed)))>0),'请填写复核依据');
for i=find(M.sufficient)'
 k=[M.obs_a(i) M.obs_b(i)]; k=k(A.block_bias(k));
 if isempty(k), continue; end
 M.excluded(i)=true; M.sufficient(i)=false;
 M.reason(i)=strjoin(unique(A.note(k))," / ");
end
T.selected=keep; D=T(keep,:);
end
