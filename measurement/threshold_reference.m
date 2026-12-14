function [P,info]=threshold_reference(file,c)
% Same reference construction as production: Z=0 foreground voting.
info=imfinfo(file); nz=numel(c.z_mm); nf=c.nframe;
assert(numel(info)==nz*nf&&all([info.BitDepth]==16),'Expected native 16-bit stack and configured page count');
assert(all([info.Width]==info(1).Width&[info.Height]==info(1).Height),'Inconsistent dimensions');
iz=find(c.z_mm==0); assert(numel(iz)==1,'Require one Z=0 position');
assert(numel(unique(c.z_mm))==nz,'Duplicate Z coordinates');
ref=zeros(info(1).Height,info(1).Width);
for k=1:nf
 I=imread(file,(iz-1)*nf+k,'Info',info);
 B=binarize_raw_frame(I,c); ref=ref+double(B)/nf;
end
a=c; a.input_mode='mask'; P=detect_patterns(ref,a); P.id=(1:height(P))';
assert(~isempty(P),'No reference patterns detected at baseline threshold');
end
