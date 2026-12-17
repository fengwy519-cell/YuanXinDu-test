function d=run_trajectory_audit(file,opt)
% V0.9.6.1. Read-only audit of archived centers, independent of fusion success.
% d=run_trajectory_audit(); plot_trajectory_point(d,7,3)
d=[]; interactive=nargin<1||isempty(file);
if nargin<2, opt=struct(); end
if ~isfield(opt,'plots'), opt.plots=true; end
if ~isfield(opt,'thresholds'), opt.thresholds=true; end
if interactive
 [fn,folder]=uigetfile('*.mat','选择 03 的 fusion.mat 或 02 的 results.mat');
 if isequal(fn,0), return; end
 file=fullfile(folder,fn);
end
[ok,info]=fileattrib(char(file)); assert(ok&&isscalar(info),'找不到测量记录');
file=info.Name; folder=fileparts(file); r=[]; p=file;
names=who('-file',file);
if any(strcmp('r',names))
 a=load(file,'r'); r=a.r;
 assert(isfield(r,'source_dir')&&isfield(r,'pairs'),'请选择融合记录或单场结果');
 [root,stage]=fileparts(fileparts(folder));
 if ~strcmp(stage,'03_FieldFusion'), root=folder; end
 [~,tag]=fileparts(strrep(r.source_dir,'\','/'));
 p=fullfile(root,'02_SingleFOV',tag,'results.mat');
 if ~isfile(p), p=fullfile(r.source_dir,'results.mat'); end
 if isfield(opt,'results_file'), p=char(opt.results_file); end
 if ~isfile(p)&&interactive
  [fn,folder]=uigetfile('results.mat','定位对应的单场结果');
  if isequal(fn,0), return; end
  p=fullfile(folder,fn);
 end
else
 assert(any(strcmp('results',names)),'请选择 03 的 fusion.mat 或 02 的 results.mat');
 root=measurement_project_root(folder);
end
assert(isfile(p),'缺少单场记录，可用 opt.results_file 指定');
a=load(p,'results'); q=a.results;
assert(isfield(q,'single_fov_version')&&isfield(q,'frames')&&isfield(q,'zstats'),'需要单场解算保存的逐帧圆心');
if ~isfield(opt,'study_root'), opt.study_root=fullfile(root,'01_ImageOptimization'); end
if ~isfolder(opt.study_root), opt.study_root=root; end
d=trajectory_audit(q,r,opt);
d.version='0.9.6.1'; d.input=file; d.results_file=p; d.options=opt;
d.output=measurement_run_dir(root,'06_TrajectoryAudit','Run');
save(fullfile(d.output,'audit.mat'),'d');
for k=fieldnames(d)'
 t=d.(k{1});
 if istable(t)&&width(t)>0, writetable(t,fullfile(d.output,[k{1} '.csv']),'Encoding','UTF-8'); end
end
disp(d.Summary); disp(d.Cache); disp(d.Inspection(1:min(10,height(d.Inspection)),:));
fprintf('轨迹分析结果  %s\n',d.output);
if opt.plots
 plot_trajectory_audit(d);
 ix=find(d.Points.worst & d.Points.analyzed);
 if isempty(ix)
  valid=find(d.Points.analyzed);
  if ~isempty(valid), [~,j]=max(d.Points.linear_rms_px(valid)); ix=valid(j); end
 end
 for i=ix'
  plot_trajectory_point(d,d.Points.fov(i),d.Points.id(i),d.output);
 end
end
% A small portable review copy, without the raw images, MAT files or local paths.
review={'Summary.csv','Inspection.csv','Points.csv','Tracks.csv','Common.csv', ...
 'Neighbors.csv','Overlap.csv','Thresholds.csv','Overview.png','Curvature.png'};
pictures=dir(fullfile(d.output,'F*_ID*.png'));
review=[review {pictures.name}];
review=review(cellfun(@(s)isfile(fullfile(d.output,s)),review));
zip(fullfile(d.output,'Review.zip'),review,d.output);
if interactive
 if ispc, winopen(d.output); end
 plot_trajectory_point(d);
end
end
