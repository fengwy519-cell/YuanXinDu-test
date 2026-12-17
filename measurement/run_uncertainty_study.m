function d=run_uncertainty_study(mode,files,opt)
% Menu 9 or run_uncertainty_study('diagnose',fusionFile).
% See UNCERTAINTY_REPORT.md for controlled threshold trials and repeat scans.
d=[]; interactive=nargin<2||isempty(files);
if nargin<3, opt=struct(); end
if ~isfield(opt,'plots'), opt.plots=true; end
if nargin<1||isempty(mode)
 [k,ok]=listdlg('Name','全视场相对远心度','PromptString','选择不确定度分析', ...
  'ListString',{'1  单次扫描、接缝与 Z 窗口','2  阈值及偏置配对对照','3  独立重扫重复性'}, ...
  'SelectionMode','single','ListSize',[340 100]);
 if ~ok, return; end
 names=["diagnose" "threshold" "repeat"]; mode=names(k);
end
mode=string(mode); assert(isscalar(mode)&&any(mode==["diagnose" "threshold" "repeat"]));
if interactive
 files={};
 while true
  [file,path]=uigetfile('fusion.mat',sprintf('选择第 %d 轮 03 下的 fusion.mat',numel(files)+1));
  if isequal(file,0), return; end
  files{end+1}=fullfile(path,file);
  if mode~="repeat", break; end
  reply=questdlg('每轮应重新走台并采集全部视场。请保留失败轮次。','独立重扫', ...
   '继续添加','已独立采集，开始统计','取消','继续添加');
  if strcmp(reply,'已独立采集，开始统计'), opt.independent=true; break; end
  if ~strcmp(reply,'继续添加'), return; end
 end
else
 files=string(files); files=cellstr(files(:));
end
assert(~isempty(files)&&(mode=="repeat"||numel(files)==1),'请检查输入轮次');
n=numel(files); R=cell(n,1); Q=R; sources=strings(n,1);
for j=1:n
 [ok,info]=fileattrib(files{j}); assert(ok&&isscalar(info),'找不到指定的 fusion.mat');
 files{j}=info.Name; b=load(files{j},'r');
 assert(isfield(b,'r')&&isfield(b.r,'source_dir')&&isfield(b.r,'summary'),'请选择本版兼容的 fusion.mat');
 r=b.r; R{j}=r; root=project_root(files{j});
 if j==1, base=root; end
 if ~r.summary.ready
  assert(mode=="repeat",'请打开已确认且通过融合的结果'); continue
 end
 [~,tag]=fileparts(strrep(r.source_dir,'\','/'));
 p=fullfile(root,'02_SingleFOV',tag,'results.mat');
 if ~isfile(p), p=fullfile(r.source_dir,'results.mat'); end
 if isfield(opt,'results_files'), paths=string(opt.results_files); p=char(paths(j)); end
 if ~isfile(p)&&interactive
  [file,path]=uigetfile('results.mat','定位本轮 02 下的 results.mat');
  if isequal(file,0), return; end
  p=fullfile(path,file);
 end
 assert(isfile(p),'未找到同轮 results.mat，请恢复 02 目录或设置 opt.results_files');
 b=load(p,'results'); q=b.results; pattern_review_plan(r,q);
 Q{j}=q; sources(j)=string(p);
end
switch mode
 case "diagnose"
  d=uncertainty_diagnosis(R{1},Q{1});
 case "threshold"
  d=uncertainty_threshold(R{1},Q{1},base,opt);
  if isempty(d), return; end
 case "repeat"
  d=uncertainty_repeats(R,Q,opt);
end
d.Inputs=table((1:n)',string(files(:)),sources,'VariableNames',{'run','fusion_mat','results_mat'});
d.output=measurement_run_dir(base,'05_Uncertainty',char(mode));
d.mode=mode; d.options=opt; d.version='0.9.6';
save(fullfile(d.output,'study.mat'),'d');
for k=fieldnames(d)'
 a=d.(k{1});
 if istable(a)&&width(a)>0, writetable(a,fullfile(d.output,[k{1} '.csv']),'Encoding','UTF-8'); end
end
disp(d.Summary); fprintf('不确定度分析结果 %s\n',d.output);
if opt.plots, plot_uncertainty_study(d); end
if interactive
 msgbox(sprintf('分析已保存到\n%s\n请先查看 Summary.csv 和 Overview.png。',d.output),'不确定度分析');
 if ispc, winopen(d.output); end
end
end

function root=project_root(file)
out=fileparts(file); [root,stage]=fileparts(fileparts(out));
if ~strcmp(stage,'03_FieldFusion'), root=out; end
end
