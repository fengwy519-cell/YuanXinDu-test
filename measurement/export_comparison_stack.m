function export_comparison_stack(folder,out,c,runs,tags)
% Overlay main four methods on same native image. Margin sweeps omitted to reduce clutter.
colors=[255 50 50;0 220 255;255 220 0;220 70 255];
names={'centroid','binary','outer','edge'};
for f=1:numel(c.x_mm)
 path=fullfile(folder,sprintf('X_%g.tif',c.x_mm(f))); info=imfinfo(path);
 nz=numel(c.z_mm); nf=c.nframe; H=info(1).Height; W=info(1).Width;
 assert(double(H)*W*3*nz*nf<3.8e9,'Comparison TIFF exceeds classic TIFF budget');
 ref=imread(path,(find(c.z_mm==0,1)-1)*nf+1,'Info',info);
 lim=stretchlim(ref,[.005 .995])*65535; if lim(2)<=lim(1), lim=[0;65535]; end
 fdir=fullfile(out,'FOVs',measurement_fov_name(f,c.x_mm(f))); if ~isfolder(fdir), mkdir(fdir); end
 file=fullfile(fdir,'Annotated_Comparison.tif');
 for z=1:nz
  for k=1:nf
   I=imread(path,(z-1)*nf+k,'Info',info);
   if isfield(c,'input_mode') && strcmp(c.input_mode,'mask'), g=uint8(~read_binary_mask(I,c))*255;
   else, g=uint8(255*min(1,max(0,(double(I)-lim(1))/(lim(2)-lim(1))))); end
   rgb=repmat(g,1,1,3);
   for j=1:4
    ix=find(strcmp(tags,names{j}),1); if isempty(ix), continue; end
    T=runs{ix}.frames; T=T(T.fov==f&T.z==c.z_mm(z)&T.frame==k&T.ok,:);
    for p=1:height(T)
     x=round(T.u(p)); y=round(T.v(p)); d=3+j*2; a=[-d:-d+2,d-2:d];
     xx=[x+a,repmat(x,1,numel(a))]; yy=[repmat(y,1,numel(a)),y+a];
     good=xx>=1&xx<=W&yy>=1&yy<=H; ind=sub2ind([H W],yy(good),xx(good));
     for ch=1:3, rgb(ind+(ch-1)*H*W)=uint8(colors(j,ch)); end
    end
   end
   if z==1&&k==1, imwrite(rgb,file,'Compression','lzw'); else, imwrite(rgb,file,'WriteMode','append','Compression','lzw'); end
  end
 end
end
end
