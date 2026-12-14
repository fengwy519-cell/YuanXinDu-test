function test_center_repeatability_metrics()
nz=9; nf=10; U=zeros(nz,nf,2); m=U; E=.3*ones(nz,nf);
for z=1:nz
 for k=1:nf
  m(z,k,1)=.01*k; U(z,k,1)=10*z+.01*k;
 end
end
q=center_repeatability_metrics(U,E,true(nz,nf),m,8,7);
assert(q.valid&&abs(q.sd)<1e-10&&abs(q.rms90-.3)<1e-10&&q.sd_raw>0);
g=true(nz,nf); g(1:3,:)=false;
q=center_repeatability_metrics(U,E,g,m,8,7); assert(~q.valid&&q.nz==6);
g=true(nz,nf); g(1,1:9)=false; E(1,:)=100;
q=center_repeatability_metrics(U,E,g,m,8,7); assert(q.valid&&q.nz==8&&abs(q.rms90-.3)<1e-10);
disp('Independent center repeatability and circle RMS tests passed');
end
