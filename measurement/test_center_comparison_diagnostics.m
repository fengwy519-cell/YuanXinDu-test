function test_center_comparison_diagnostics()
a=true(9,10); f=a; f(1:3,:)=false;
q=center_comparison_diagnostics(a,f,f,a,8,7,.75);
assert(q.reason=="partial_clipping"&&q.lost_partial_frames==30&&q.comparison_z==6);
f=a; s=a; s(1:3,:)=false; q=center_comparison_diagnostics(a,f,s,a,8,7,.75);
assert(q.reason=="common_support_loss"&&q.lost_common_frames==30);
m=a; m(1:3,:)=false; q=center_comparison_diagnostics(a,a,a,m,8,7,.75);
assert(q.reason=="motion_invalid"&&q.lost_motion_frames==30);
q=center_comparison_diagnostics(a,a,a,a,8,7,.75); assert(q.reason=="ok");
assert(79/80>=.95 && 14/15>=.90 && ~(8/9>=.90));
disp('Comparison diagnostics tests passed');
end
