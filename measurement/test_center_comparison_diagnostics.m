function test_center_comparison_diagnostics()
a=true(9,10); b=a; b(1:3,:)=false;
q=center_comparison_diagnostics(b,b,a,8,7,.75);
assert(q.reason=="geometry_insufficient"&&q.lost_geometry_frames==30&&q.comparison_z==6);
q=center_comparison_diagnostics(a,b,a,8,7,.75);
assert(q.reason=="common_support_loss"&&q.lost_common_frames==30);
q=center_comparison_diagnostics(a,a,b,8,7,.75);
assert(q.reason=="motion_invalid"&&q.lost_motion_frames==30);
q=center_comparison_diagnostics(a,a,a,8,7,.75); assert(q.reason=="ok");
disp('Comparison diagnostics tests passed');
end
