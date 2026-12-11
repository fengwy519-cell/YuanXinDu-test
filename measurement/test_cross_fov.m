function test_cross_fov()
% Synthetic two FOVs, signed X mapping, known duplicate points and 0.04mm jitter.
c=cfg_cross_fov(); c.export_excel=false; c.export_plots=false;
q.config=cfg_measurement(); q.config.x_mm=[4.5 -5.5]; q.config.R=eye(2); q.config.method='outer';
p=.0065; W=2048; H=800; q.output=tempname; mkdir(q.output); guard=onCleanup(@()rmdir(q.output,'s'));
q.coverage=table((1:2)',repmat(W,2,1),repmat(H,2,1),'VariableNames',{'fov','width_px','height_px'});
Z=table(); xs={[0 1 5],[0 1 -8]}; 
for f=1:2
 x=xs{f}'; u=(W+1)/2+(q.config.x_mm(f)-x+(f-1)*.04)/p; v=repmat((H+1)/2,3,1);
 q.detected{f}=table(u,v,repmat(38,3,1),repmat("A2",3,1),(1:3)','VariableNames',{'u','v','r','type','id'});
 for k=1:3
  z=q.config.z_mm(:); m=numel(z); slope=-.1*x(k)/6.5;
  Z=[Z;table(repmat(f,m,1),repmat(k,m,1),z,repmat(10,m,1),u(k)+slope*z,v(k)+0*z,repmat(.02,m,1),repmat(.02,m,1),'VariableNames',{'fov','id','z','n','u','v','sd_u','sd_v'})];
 end
end
q.zstats=Z; r=run_cross_fov(q,c);
assert(height(r.matches)==2 && height(r.dedup)==4);
assert(max(abs(r.matches.distance_mm-.04))<1e-8);
assert(max(abs(r.matches.dtx))<1e-8);
assert(abs(r.relative_dedup.x-.65)<1e-5);
disp('Synthetic cross FOV test passed');
end
