function s=run_locator_study(file,rawdir,results)
% Standalone study. A saved locator_cache.mat can be selected to skip TIFF.
s=[]; ask=nargin<1||isempty(file);
if ask
 [fn,path]=uigetfile('*.mat','选择未经人工取舍的 Confirm/fusion.mat 或 08 的 locator_cache.mat');
 if isequal(fn,0), return; end
 file=fullfile(path,fn);
end
if nargin<2, rawdir=''; end
[ok,info]=fileattrib(char(file)); assert(ok,'找不到输入'); file=info.Name;
[folder,name]=fileparts(file);
if strcmp(name,'locator_cache')
 a=load(file,'q','r','A','source','base'); q=a.q; r=a.r; A=a.A; source=a.source;
 base=fileparts(fileparts(folder));
else
 a=load(file,'r'); r=a.r;
 assert(r.summary.ready&&~isfield(r.config,'pattern_review')&&isempty(r.config.exclude_key), ...
  '请选择未经人工取舍且通过核验的 Confirm/fusion.mat');
 [base,stage]=fileparts(fileparts(folder)); if ~strcmp(stage,'03_FieldFusion'), base=folder; end
 if nargin<3||isempty(results)
  [~,tag]=fileparts(strrep(r.source_dir,'\','/'));
  results=fullfile(base,'02_SingleFOV',tag,'results.mat');
  if ~isfile(results), results=fullfile(r.source_dir,'results.mat'); end
  if ~isfile(results)&&ask
   [fn,path]=uigetfile('results.mat','选择对应的 02 单场记录'); if isequal(fn,0), return; end
   results=fullfile(path,fn);
  end
 end
 a=load(results,'results'); q=a.results;
 trajectory_audit(q,r,struct('thresholds',false));
 paths=review_image_paths(q,base,rawdir);
 if ~all(cellfun(@isfile,paths))&&ask
  folder=uigetdir(base,'选择 X_*.tif 所在目录'); if isequal(folder,0), return; end
  paths=review_image_paths(q,base,folder);
 end
 assert(all(cellfun(@isfile,paths)),'缺少对应的 X_*.tif');
 source=struct('fusion',file,'results',results,'paths',{paths});
 A=locator_images(q,r.overlap_observations,paths);
end
out=measurement_run_dir(base,'08_LocatorStudy','Run');
save(fullfile(out,'locator_cache.mat'),'q','r','A','source','base','-v7.3');
fprintf('逐帧定位缓存  %s\n',out);
s=struct('output',out,'source',source,'version','0.9.8','seed',r.report.seed, ...
 'draws',numel(r.report.draws_mrad),'step_mm',median(diff(sort(q.config.z_mm(:))))/5);
[s.Points,s.Correlation,s.Plane,s.Layers]=locator_diagnostics(A,q,r);
s.Failures=A(A.stat_keep&~isfinite(A.strict_u),:);
[s.Summary,s.Quality,s.Seams,s.Models]=locator_compare(A,q,r,s.Points.focus_mm);
s.FocusRepeat=locator_focus_repeat(A,q,r,s.Models,s.Points);
save(fullfile(out,'locator.mat'),'s','-v7.3');
for name=fieldnames(s)'
 v=s.(name{1}); if istable(v)&&width(v)>0, writetable(v,fullfile(out,[name{1} '.csv']),'Encoding','UTF-8'); end
end
disp(s.Summary); disp(s.Plane);
plot_locator_study(s);
end
