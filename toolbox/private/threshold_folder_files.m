function [paths,x,c]=threshold_folder_files(folder,c)
% Discover all X_<coordinate>.tif files, sorted descending X. No subset.
assert(isfolder(folder),'Select a raw image folder');
a=dir(folder); paths={}; x=[];
for i=1:numel(a)
 if a(i).isdir, continue; end
 t=regexp(a(i).name,'^X_([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)\.tif$','tokens','once','ignorecase');
 if isempty(t), continue; end
 xi=str2double(t{1}); assert(isfinite(xi),'Invalid X coordinate');
 x(end+1)=xi; paths{end+1}=fullfile(folder,a(i).name);
end
assert(~isempty(x),'No X_<coordinate>.tif files found');
assert(numel(unique(x))==numel(x),'Duplicate X positions');
[x,ix]=sort(x,'descend'); paths=paths(ix); c.x_mm=x;
% Formal measurement uses sprintf X_%g.tif; enforce same file convention.
for i=1:numel(x)
 [~,n,e]=fileparts(paths{i}); assert(strcmp([n e],sprintf('X_%g.tif',x(i))),'Rename %s to X_%g.tif for production compatibility',[n e],x(i));
 info=imfinfo(paths{i});
 assert(numel(info)==numel(c.z_mm)*c.nframe&&all([info.BitDepth]==16),'Page count/bit depth mismatch: %s',paths{i});
 if i==1, sz=[info(1).Width info(1).Height]; end
 assert(isequal(sz,[info(1).Width info(1).Height]),'各视场裁切尺寸不一致: %s',paths{i});
 assert(all([info.Width]==info(1).Width&[info.Height]==info(1).Height),'Inconsistent page size: %s',paths{i});
end
end
