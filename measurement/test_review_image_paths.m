function test_review_image_paths()
folder=tempname; mkdir(folder); cleanup=onCleanup(@()rmdir(folder,'s'));
root=fullfile(folder,'Results','project');
opt=fullfile(root,'01_ImageOptimization'); mkdir(opt);
src=fullfile(folder,'raw,图像'); mkdir(src);
q.config.x_mm=[4.5 -5.5 0 8 9];
names=arrayfun(@(x)sprintf('X_%g.tif',x),q.config.x_mm,'UniformOutput',false);
files=cellfun(@(n)fullfile(src,n),names,'UniformOutput',false);
for i=1:numel(names), imwrite(uint16(ones(2)),files{i}); end
local=fullfile(folder,names{1}); copyfile(files{1},local);
q.raw_files={files{1},files{2}};
csv=fullfile(opt,'FOV_Manifest.csv');
fid=fopen(csv,'wt','n','UTF-8');
fprintf(fid,'%s视场 编号,位置 X,原图路径,外圆结果\n',char(65279));
fprintf(fid,'3,0,"%s",study.mat\n',files{3});
fprintf(fid,'4,8,missing.tif,study.mat\n');
fprintf(fid,'5,9,"%s",study.mat\n',files{1});
fclose(fid);
d=fullfile(opt,'Studies','F4'); mkdir(d);
r.config.x_mm=8; r.source_file=files{4}; save(fullfile(d,'outer_study.mat'),'r');
q.study_paths={'','','',fullfile('old','Studies','F4','outer_study.mat')};
p=review_image_paths(q,root);
assert(strcmp(p{1},local)&&strcmp(p{2},files{2})&&strcmp(p{3},files{3}));
assert(strcmp(p{4},files{4})&&isempty(p{5}));
manual=review_image_paths(q,root,src); assert(isequal(manual,files(:)));
q=rmfield(q,'raw_files'); delete(csv);
p=review_image_paths(q,root); assert(strcmp(p{1},local)&&isempty(p{2})&&strcmp(p{4},files{4}));
end
