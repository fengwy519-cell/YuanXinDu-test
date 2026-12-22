function s=run_locator_study(file,rawdir,results)
% Direct ESF scans already contain the fitted frame coordinates. Only legacy
% binary fusion records need the original images and a second independent fit.
s=[]; direct=false;
if nargin<2, rawdir=''; end
[ok,info]=fileattrib(char(file)); assert(ok,'找不到输入'); file=info.Name;
[folder,name]=fileparts(file);
if strcmp(name,'locator_cache')
 a=load(file,'q','r','A','source','base'); q=a.q; r=a.r; A=a.A; source=a.source;
 [base,stage]=fileparts(fileparts(folder));
 if ~strcmp(stage,'08_LocatorStudy'), base=folder; end
 validate_scan(q,r);
else
 a=load(file,'r'); r=a.r;
 assert(r.summary.ready&&r.config.confirmed&&~isfield(r.config,'pattern_review')&&isempty(r.config.exclude_key), ...
  '请选择未经人工取舍且通过核验的 Confirm/fusion.mat');
 [base,stage]=fileparts(fileparts(folder)); if ~strcmp(stage,'03_FieldFusion'), base=folder; end
 if nargin<3||isempty(results)
  [~,tag]=fileparts(strrep(r.source_dir,'\','/'));
  results=fullfile(base,'02_SingleFOV',tag,'results.mat');
  if ~isfile(results), results=fullfile(r.source_dir,'results.mat'); end
  if ~isfile(results)
   [fn,path]=uigetfile('results.mat','选择对应的 02 单场记录'); if isequal(fn,0), return; end
   results=fullfile(path,fn);
  end
 end
 a=load(results,'results'); q=a.results;
 validate_scan(q,r);
 direct=strcmp(q.config.method,'esf');
 if direct
  A=q.frames;
  source=struct('fusion',file,'results',results);
 else
  paths=review_image_paths(q,base,rawdir);
  if ~all(cellfun(@isfile,paths))
   folder=uigetdir(base,'选择 X_*.tif 所在目录'); if isequal(folder,0), return; end
   paths=review_image_paths(q,base,folder);
  end
  assert(all(cellfun(@isfile,paths)),'缺少对应的 X_*.tif');
  source=struct('fusion',file,'results',results,'paths',{paths});
  A=locator_images(q,r.overlap_observations,paths);
 end
end
out=measurement_run_dir(base,'08_LocatorStudy','Run');
s=struct('output',out,'source',source,'version','0.9.10','seed',r.report.seed, ...
 'draws',numel(r.report.draws_mrad));
s.Points=focus_points(A,q,r);
if direct
 s.direct_esf=true;
 s.Models.esf=struct('fusion',r,'frames',q.frames,'zstats',q.zstats);
 s.Quality=q.patterns; s.Quality.method=repmat("esf",height(q.patterns),1);
 s.Seams=r.edges; s.Seams.method=repmat("esf",height(r.edges),1);
 h=r.report.summary;
 worst=compose("F%d/%d  F%d/%d",h.fov_a,h.id_a,h.fov_b,h.id_b);
 s.Summary=table("ESF",true,sum(q.zstats.n(q.zstats.fit_used)),nnz(q.patterns.ok), ...
  height(r.report.points),min(r.edges.n_fit),h.relative_xy_mrad,h.U_cond_k2_mrad,worst,"通过", ...
  'VariableNames',{'method','valid','frames','qualified','points','min_pairs','T','U','worst','reason'});
else
 save(fullfile(out,'locator_cache.mat'),'q','r','A','source','base','-v7.3');
 fprintf('逐帧定位缓存  %s\n',out);
 [s.Summary,s.Quality,s.Seams,s.Models]=solve_esf(A,q,r);
end
save(fullfile(out,'locator.mat'),'s','-v7.3');
for name={'Summary','Quality','Seams','Points'}
 v=s.(name{1});
 if width(v)>0, writetable(v,fullfile(out,[name{1} '.csv']),'Encoding','UTF-8'); end
end
disp(s.Summary);
end

function P=focus_points(A,q,r)
% Width statistics use the retained frames, as in the full workflow.
P=r.overlap_observations(:,{'obs','fov','id','type','x','y','ok'});
Z=q.zstats; [ok,j]=ismember([A.fov A.id A.z],[Z.fov Z.id Z.z],'rows'); assert(all(ok));
widths=nan(height(Z),1);
for k=1:height(Z)
 ix=j==k&A.stat_keep;
 wd=median([A.wr(ix) A.wb(ix) A.wl(ix) A.wt(ix)],2,'omitnan');
 if nnz(isfinite(wd))>=q.refine_config.min_frames, widths(k)=median(wd,'omitnan'); end
end
P.focus_mm=nan(height(P),1);
for i=1:height(P)
 k=find(Z.fov==P.fov(i)&Z.id==P.id(i)); [z,ord]=sort(Z.z(k));
 P.focus_mm(i)=locator_focus(z,widths(k(ord)));
end
end
