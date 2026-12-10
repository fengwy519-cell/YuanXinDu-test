function test_measurement()
% Synthetic 16-bit stack, known signed shifts, symmetric defocus.
here=fileparts(mfilename('fullpath')); addpath(here);
c=cfg_measurement(); c.x_mm=[0 10]; c.export_excel=false; c.export_overlay=false;
folder=tempname; mkdir(folder); cleanup=onCleanup(@()rmdir(folder,'s'));
[X,Y]=meshgrid(1:320,1:320); truth=[0.2 -0.1;-0.2 0.1];
for f=1:2
 file=fullfile(folder,sprintf('X_%g.tif',c.x_mm(f)));
 for z=c.z_mm
  u=160.3+z*truth(f,1)/c.pixel_um; v=160.7+z*truth(f,2)/c.pixel_um;
  d=hypot(X-u,Y-v); I=uint16(45000-30000*0.5.*erfc((d-500/c.pixel_um)/(sqrt(2)*(1+abs(z)*2))));
  for k=1:c.nframe
   if exist(file,'file'), imwrite(I,file,'WriteMode','append'); else, imwrite(I,file); end
  end
 end
end
r=run_measurement(folder,c);
assert(height(r.valid)==2,'Expected two valid patterns');
assert(max(abs(r.valid.tx-truth(:,1)))<0.02);
assert(max(abs(r.valid.ty-truth(:,2)))<0.02);
assert(abs(r.relative.xy-hypot(.2,.1))<.02);
disp('Synthetic smoke test passed');
end
