function [paths,x,pages]=scan_files(folder)
% Discover all X_<coordinate>.tif files, sorted descending X. No subset.
assert(isfolder(folder),'请选择原始图像目录。');
a=dir(folder); paths={}; x=[];
for i=1:numel(a)
 if a(i).isdir, continue; end
 t=regexp(a(i).name,'^X_([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)\.tif$','tokens','once','ignorecase');
 if isempty(t), continue; end
 xi=str2double(t{1}); assert(isfinite(xi),'文件名中的 X 坐标无效。');
 x(end+1)=xi; paths{end+1}=fullfile(folder,a(i).name);
end
assert(~isempty(x),'所选目录中未找到 X_坐标.tif 文件。');
assert(numel(unique(x))==numel(x),'不同文件的 X 坐标重复。');
[x,ix]=sort(x,'descend'); paths=paths(ix);
% Formal measurement uses sprintf X_%g.tif; enforce same file convention.
for i=1:numel(x)
 [~,n,e]=fileparts(paths{i}); assert(strcmp([n e],sprintf('X_%g.tif',x(i))),'请将 %s 重命名为 X_%g.tif。',[n e],x(i));
 info=imfinfo(paths{i});
 assert(all([info.BitDepth]==16),'请使用 16 位灰度 TIFF，检查 %s。',paths{i});
 if i==1, pages=numel(info); end
 assert(numel(info)==pages,'各视场页数不一致。首个文件 %d 页，%s 为 %d 页。',pages,[n e],numel(info));
 if i==1, sz=[info(1).Width info(1).Height]; end
 assert(isequal(sz,[info(1).Width info(1).Height]),'各视场裁切尺寸不一致: %s',paths{i});
 assert(all([info.Width]==info(1).Width&[info.Height]==info(1).Height),'同一个 TIFF 中的图像尺寸不一致，请检查 %s。',paths{i});
end
end
