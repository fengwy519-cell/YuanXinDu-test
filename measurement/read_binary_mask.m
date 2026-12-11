function B=read_binary_mask(I,c)
% Decode actual stored values, not ImageJ LUT. Supports logical, 8/16 bit.
assert(ismatrix(I),'Expected grayscale binary image');
lo=min(I(:)); hi=max(I(:));
if lo==hi, B=false(size(I)); return; end
assert(all(I(:)==lo | I(:)==hi),'Mask input has more than two gray levels');
if strcmp(c.mask_polarity,'dark'), B=I==lo;
elseif strcmp(c.mask_polarity,'bright'), B=I==hi;
else, error('mask_polarity must be dark or bright'); end
end
