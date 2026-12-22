function [P,info]=detect_reference_circles(file,c)
% Same reference construction as production: Z=0 foreground voting.
info=imfinfo(file); nz=numel(c.z_mm); nf=c.nframe;
assert(numel(info)==nz*nf&&all([info.BitDepth]==16),'Expected native 16-bit stack and configured page count');
assert(all([info.Width]==info(1).Width&[info.Height]==info(1).Height),'Inconsistent dimensions');
iz=find(c.z_mm==0); assert(numel(iz)==1,'Require one Z=0 position');
assert(numel(unique(c.z_mm))==nz,'Duplicate Z coordinates');
ref=zeros(info(1).Height,info(1).Width);
for k=1:nf
 I=imread(file,(iz-1)*nf+k,'Info',info);
 J=esf_grayscale(I,c);
 if max(J(:))>min(J(:))
  ref=ref+double(J<=graythresh(J)*65535);
 end
end
P=detect_patterns(ref/nf,c); P.id=(1:height(P))';
assert(~isempty(P),'%s 的 Z=0 层未检出完整圆。请核对零位、裁切、像元尺寸和标靶半径。',file);
end
