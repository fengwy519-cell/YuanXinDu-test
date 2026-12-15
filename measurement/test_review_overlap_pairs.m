function test_review_overlap_pairs()
c=cfg_field_fusion(); k=(1:4)'; u=ones(4,1);
M=table(k,u,u,k,2*u,k,[0;.1;1.6;.05],0*u,0*u,true(4,1), ...
 'VariableNames',{'match_id','edge','fov_a','id_a','fov_b','id_b','dtx','dty','support_shift_mrad','sufficient'});
M.obs_a=k; M.obs_b=k+4;
T=table([k;k],'VariableNames',{'group'}); D=T(1:4,:);
[A,B]=review_overlap_pairs(M,D,T,c);
assert(all(A.sufficient)&&isequal(B,D)&&isequal(find(A.omit_gate_ok),3));
c.exclude_key=[1 3 2 3]; c.exclude_reason='synthetic anomaly';
[A,B]=review_overlap_pairs(M,D,T,c);
assert(~A.sufficient(3)&&nnz(A.excluded)==1&&isequal(B,D));
c.exclude_point=true;
[A,B]=review_overlap_pairs(M,D,T,c);
assert(A.exclude_point(3)&&isequal(B.group,[1;2;4]));
failed=false;
try, review_overlap_pairs(M(3:4,:),D,T,c); catch, failed=true; end
assert(failed);
end
