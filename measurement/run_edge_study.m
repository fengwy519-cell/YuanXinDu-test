function s=run_edge_study(file,rawdir,results)
% Read-only comparison of edge localisation, field position and tilt models.
s=[]; interactive=nargin<1||isempty(file);
if interactive
 [name,path]=uigetfile('fusion.mat','选择 03 中已确认的 fusion.mat');
 if isequal(name,0), return; end
 file=fullfile(path,name);
end
if nargin<2, rawdir=''; end
a=load(file,'r'); r=a.r;
assert(r.summary.ready&&isfield(r,'report'),'请选择核验通过的 Confirm 或 Review 结果');
[base,stage]=fileparts(fileparts(fileparts(char(file))));
if ~strcmp(stage,'03_FieldFusion'), base=fileparts(char(file)); end
if nargin<3||isempty(results)
 [~,tag]=fileparts(strrep(r.source_dir,'\','/'));
 results=fullfile(base,'02_SingleFOV',tag,'results.mat');
 if ~isfile(results), results=fullfile(r.source_dir,'results.mat'); end
 if ~isfile(results)&&interactive
  [name,path]=uigetfile('results.mat','定位对应的 02 单视场结果');
  if isequal(name,0), return; end
  results=fullfile(path,name);
 end
end
a=load(results,'results'); q=a.results; T=r.overlap_observations;
d=trajectory_audit(q,r,struct('thresholds',false));
P=sortrows(d.Points,'obs'); assert(isequal(P.obs,T.obs));
s=struct('version','0.9.7','fusion',file,'results',results,'pixel_um',q.config.pixel_um, ...
 'R',q.config.R,'draws',numel(r.report.draws_mrad),'seed',r.report.seed);
[s.Modes,s.Field]=edge_modes(q,r,[],[]);
s.Overlap=d.Overlap;
[~,ia]=ismember([s.Overlap.fov_a s.Overlap.id_a],[P.fov P.id],'rows');
[~,ib]=ismember([s.Overlap.fov_b s.Overlap.id_b],[P.fov P.id],'rows');
s.Overlap.type=P.type(ia); s.Overlap.du=P.u_ref(ib)-P.u_ref(ia);
s.Overlap.dv=P.v_ref(ib)-P.v_ref(ia);
s.Overlap.dcy=s.Overlap.cy_b-s.Overlap.cy_a;
paths=review_image_paths(q,base,rawdir);
if ~all(cellfun(@isfile,paths))&&interactive
 folder=uigetdir(base,'选择 X_*.tif 所在目录，取消则仅分析坐标');
 if ~isequal(folder,0), paths=review_image_paths(q,base,folder); end
end
s.paths=paths; s.Edges=table(); s.profiles=[]; s.image_status="未找到全部 TIFF";
s.output=measurement_run_dir(base,'07_EdgeStudy','Run');
if all(cellfun(@isfile,paths))
 try
  [s.Edges,local,s.profiles]=edge_images(q,T,paths);
  s.image_status="完成";
 catch ex
  s.image_status=string(ex.message);
  warning('%s',getReport(ex,'basic','hyperlinks','off'));
 end
end
s.Points=edge_points(P,q,s.Edges);
if ~isempty(s.Edges)
 [s.Modes,s.Field]=edge_modes(q,r,s.Points.focus_mm,local);
end
s.Spatial=spatial(s.Points);
save(fullfile(s.output,'study.mat'),'s');
for key=fieldnames(s)'
 v=s.(key{1});
 if istable(v)&&width(v)>0
  writetable(v,fullfile(s.output,[key{1} '.csv']),'Encoding','UTF-8');
 end
end
disp(s.image_status); disp(s.Modes); disp(s.Spatial); fprintf('专项结果  %s\n',s.output);
plot_edge_study(s);
end

function S=spatial(P)
S=table();
for group=["A1","A2"]
 k=P.analyzed&string(P.type)==group;
 for key=["x","y","u_ref","v_ref"]
  x=P.(key)(k); a=P.cx_px_mm2(k); b=P.cy_px_mm2(k);
  row=table(group,key,nnz(k),median(a),median(b),NaN,NaN, ...
   'VariableNames',{'type','coordinate','n','cx','cy','corr_cx','corr_cy'});
  if nnz(k)>=3&&std(x)>0
   C=corrcoef([x a b]); row.corr_cx=C(1,2); row.corr_cy=C(1,3);
  end
  S=[S;row]; %#ok<AGROW>
 end
end
end
