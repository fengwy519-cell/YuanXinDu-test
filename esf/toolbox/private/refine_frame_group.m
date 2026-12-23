function [keep,flag,usable,limits]=refine_frame_group(uv,geometry_ok,c)
% Robust paired U/V rejection; never replace original coordinates.
valid=geometry_ok & all(isfinite(uv),2); keep=valid; flag=false(size(valid));
limits=[NaN NaN];
if nnz(valid)>=4
 a=uv(valid,:); med=median(a,1); sig=1.4826*median(abs(a-med),1);
 limits=max(c.frame_floor_px,c.frame_mad_k*sig);
 flag(valid)=any(abs(a-med)>limits,2);
end
budget=floor(c.max_frame_reject_fraction*size(uv,1));
if nnz(flag)>budget
 keep(:)=false; usable=false; return
end
keep=valid & ~flag; usable=nnz(keep)>=c.min_frames;
end
