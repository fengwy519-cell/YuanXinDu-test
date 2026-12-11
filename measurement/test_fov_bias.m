function test_fov_bias()
% Known three-FOV chain; exact offsets, singleton and disconnected cases.
root=tempname; mkdir(root); guard=onCleanup(@()rmdir(root,'s'));
c=cfg_fov_bias(); c.reference_fov=2; c.export_excel=false; c.export_plots=false;
fov=[1;1;2;2;2;2;3;3]; obs=(1:8)'; type=repmat("A1",8,1);
x=[0;1;0;1;2;3;2;3]; tx=x*.1+[2;2;0;0;0;0;-1;-1]; ty=x*.2+[3;3;0;0;0;0;1;1];
q.output=root; q.observations=table(obs,fov,type,x,tx,ty,true(8,1),'VariableNames',{'obs','fov','type','x','tx','ty','ok'});
q.coverage=table((1:3)',[10;0;-10],'VariableNames',{'fov','stage_x_mm'});
q.edges=table([1;2],[1;2],[2;3],'VariableNames',{'edge','fov_a','fov_b'});
q.matches=table([1;1;2;2],[1;2;5;6],[3;4;7;8],[1;1;2;2],[2;2;3;3],true(4,1),'VariableNames',{'edge','obs_a','obs_b','fov_a','fov_b','both_ok'});
q.dedup=q.observations([1 2 5 6],:);
r=run_fov_bias(q,c);
assert(max(abs(r.bias.bias_x-[2;0;-1]))<1e-10);
assert(abs(r.relative_corrected.xy-hypot(.3,.6)/2)<1e-10);
assert(all(r.edges.shape_rel_xy<1e-10));
q.matches.both_ok(2)=false; r=run_fov_bias(q,c);
assert(r.summary.low_confidence && isnan(r.bias.U_bias_x_scatter(1)) && r.edges.status(1)=="single_pair_unverified");
q.matches.both_ok(1)=false; r=run_fov_bias(q,c); assert(~r.summary.connected && isnan(r.relative_corrected.xy));
disp('Bias correction smoke tests passed');
end
