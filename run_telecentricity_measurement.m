function session=run_telecentricity_measurement()
% V0.9.3 Desktop entry. Existing numerical functions remain independently usable.
addpath(fullfile(fileparts(mfilename('fullpath')),'measurement'));
session=struct('quality_file','','results_file','','preview_dir','','fusion_dir','','final_dir','');
items={'1  新实验：从原始 TIFF 到全视场结果','2  仅运行图像参数寻优', ...
 '3  从 center_quality.mat 开始单视场解算','4  从 results.mat 开始跨视场融合', ...
 '5  从 study_manifest.mat 重新排名','6  从 fusion.mat 补绘重合图案一致性图', ...
 '7  查看本次测量配置与结果'};
[mode,ok]=listdlg('Name','相机法远心度测量 V0.9.3','PromptString','选择起点', ...
 'ListString',items,'SelectionMode','single','ListSize',[465 195],'OKString','开始','CancelString','取消');
if ~ok, return; end
if mode==7
 file=pick('*.mat','选择 center_quality.mat、results.mat 或 fusion.mat');
 if ~isempty(file), inspect_run(file); end
 return
elseif mode==6
 file=pick('fusion.mat','选择跨视场融合结果');
 if isempty(file), return; end
 plot_overlap_consistency(file); session.fusion_dir=fileparts(file); show_dir(session.fusion_dir);
 return
elseif mode==5
 file=pick('study_manifest.mat','选择寻优扫描清单');
 if isempty(file), return; end
 a=rank_center_quality(file);
elseif mode<=2
 folder=uigetdir(pwd,'选择本轮原始 TIFF 目录');
 if isequal(folder,0), return; end
 cfg=setup_scan(folder);
 if isempty(cfg), return; end
 a=optimize_threshold_folder(folder,cfg);
 if isempty(a), return; end
elseif mode==3
 session.quality_file=pick('center_quality.mat','选择图像参数寻优结果');
 if isempty(session.quality_file), return; end
else
 session.results_file=pick('results.mat','选择单视场测量结果');
 if isempty(session.results_file), return; end
end
if ismember(mode,[1 2 5])
 session.quality_file=fullfile(a.output,'center_quality.mat');
 show_dir(a.output);
 if isempty(a.recommended_cfg)
  warndlg('无推荐方案，请检查中心定位、有效覆盖率及配准质量。','寻优结果'); return
 end
 if mode==2, return; end
 if ~proceed(sprintf('请检查 02_Field_Quality.png 及各场覆盖率。\n推荐阈值算法 %s，设定值 %.0f DN。', ...
   char(a.best_candidate.threshold_method),a.best_candidate.configured_DN),'继续单场解算'), return; end
end
if mode~=4
 sc=cfg_single_fov();
 q=run_single_fov(session.quality_file,sc);
 session.results_file=fullfile(q.output,'results.mat');
 show_dir(q.output); disp(q.single_fov);
 if height(q.single_fov)<2
  msgbox('只有一个视场，已输出场内测量结果。','单视场测量'); return
 end
 if ~proceed(sprintf('请核对 Summary.png 和 Summary.csv。\n共 %d 个视场，通过 %d / %d 个图案观测。', ...
   height(q.single_fov),sum(q.single_fov.qualified),sum(q.single_fov.detected)),'继续跨场融合'), return; end
else
 data=load(session.results_file,'results');
 assert(isfield(data,'results')&&isfield(data.results,'single_fov_version'),'请选择单视场 results.mat');
 q=data.results; q.output=fileparts(session.results_file);
 if numel(q.config.x_mm)<2, warndlg('融合至少需要两个视场。'); return; end
end
fc=setup_fusion(q); if isempty(fc), return; end
preview=run_field_fusion(q,fc);
session.preview_dir=preview.output; show_dir(preview.output);
if ~fusion_review_allowed(preview)
 warndlg('本轮未满足融合条件。请检查 Overlap.csv、Match_Map.png 和有效观测数量。','跨视场复核'); return
end
msg=sprintf(['请先查看 Match_Map.png 和 Overlap_Consistency.png。\n' ...
 '%d 个视场，%d 对图案参与偏置估计，去重后 %d 点。\n' ...
 '请确认所有配对对应同一物理图案。未确认时仅保留预览。'], ...
 numel(q.config.x_mm),sum(preview.edges.n_fit),height(preview.candidate));
if ~proceed(msg,'确认配对并生成汇报包'), return; end
fc.confirmed=true;
r=run_field_fusion(q,fc);
session.fusion_dir=r.output; session.final_dir=r.final_output;
if r.summary.ready
 disp(r.report.summary); show_dir(r.final_output);
else
 show_dir(r.output); warndlg('本轮未生成汇报包，请检查 FusionSummary.csv。');
end
end

function file=pick(filter,label)
[name,root]=uigetfile(filter,label); file='';
if ~isequal(name,0), file=fullfile(root,name); end
end

function yes=proceed(message,action)
stop='保留当前结果并退出';
answer=questdlg(message,'测量复核',action,stop,stop);
yes=strcmp(answer,action);
end

function show_dir(path)
fprintf('输出目录  %s\n',path);
if ispc
 try, winopen(path); catch, warning('请手动打开上方输出目录。'); end
end
end

function cfg=setup_scan(folder)
cfg=[];
items={'90 页：9 个 Z，每个 10 帧，-2 至 +2 mm','330 页：11 个 Z，每个 30 帧，-2.5 至 +2.5 mm','自定义 Z 坐标和帧数'};
[m,ok]=listdlg('Name','采集方案','PromptString','按实际采集记录选择，下一步可修改顺序', ...
 'SelectionMode','single','ListString',items,'ListSize',[420 95]);
if ~ok, return; end
z={'-2 -1.5 -1 -0.5 0 0.5 1 1.5 2','-2.5 -2 -1.5 -1 -0.5 0 0.5 1 1.5 2 2.5',''};
nf={'10','30',''}; values={z{m},nf{m},'6.5','-1 1',''};
while true
 values=inputdlg({'按采集顺序填写 Z 坐标 (mm)，以空格分隔','每个 Z 连续采集的帧数', ...
  '像元尺寸 (μm)','U、V 方向符号（分别对应 X、Y）','输出根目录（留空使用原图目录下的 Results）'}, ...
  '采集参数',[1 70],values);
 if isempty(values), return; end
 try
  candidate=scan_settings_from_text(values);
  [paths,x,candidate]=threshold_folder_files(folder,candidate);
 catch err
  uiwait(errordlg(err.message,'请检查采集参数及文件命名','modal')); continue
 end
 disp(paths(:)); k=find(candidate.z_mm==0);
 msg=sprintf(['共 %d 个视场，X (mm) = %s\nZ (mm) = %s\n每个文件 %d 页，Z=0 为第 %d 至 %d 页。\n' ...
  '请核对视场数量及实际扫描顺序，页数不能验证顺序。'],numel(x),mat2str(x),mat2str(candidate.z_mm), ...
  numel(candidate.z_mm)*candidate.nframe,(k-1)*candidate.nframe+1,k*candidate.nframe);
 answer=questdlg(msg,'采集预检','进入阈值预览','修改参数','退出','修改参数');
 if strcmp(answer,'进入阈值预览'), cfg=candidate; return; end
 if ~strcmp(answer,'修改参数'), return; end
end
end

function fc=setup_fusion(q)
fc=[]; base=cfg_field_fusion();
values={num2str(base.cross.sensor_size_px),'',num2str(base.draws)};
if isfield(q.config,'crop_y_start_px'), values{2}=num2str(q.config.crop_y_start_px(:)'); end
while true
 values=inputdlg({'原传感器宽、高 (px)，以空格分隔', ...
  'Y 裁切首行（从 1 计，留空表示各场同裁切、以裁切中心为原点）', ...
  '不确定度模拟次数（至少 100）'},'跨视场参数',[1 70],values);
 if isempty(values), return; end
 wh=str2double(regexp(strtrim(values{1}),'\s+','split'));
 rows=[]; if ~isempty(strtrim(values{2})), rows=str2double(regexp(strtrim(values{2}),'\s+','split')); end
 draws=str2double(values{3}); v=[wh rows draws];
 good=isreal(v)&&all(isfinite(v))&&all(v>0&v==fix(v))&&numel(wh)==2&&draws>=100;
 good=good&&all(q.coverage.width_px==wh(1))&&all(q.coverage.height_px<=wh(2));
 if isempty(rows)
  good=good&&numel(unique(q.coverage.height_px))==1;
 else
  good=good&&(isscalar(rows)||numel(rows)==height(q.coverage))&&all(rows(:)+q.coverage.height_px-1<=wh(2));
 end
 if good, break; end
 uiwait(errordlg('请核对尺寸、裁切范围和模拟次数。各场首行可按 X 降序逐一填写。','参数无效','modal'));
end
fc=base; fc.cross.sensor_size_px=wh; fc.cross.crop_y_start_px=rows; fc.draws=draws;
end

function inspect_run(file)
[folder,name]=fileparts(file);
switch name
 case 'center_quality'
  data=load(file,'a'); disp(data.a.best_candidate); disp(data.a.recommended_cfg);
 case 'results'
  data=load(file,'results'); disp(data.results.config); disp(data.results.refine_config); disp(data.results.single_fov);
 case 'fusion'
  data=load(file,'r'); disp(data.r.config); disp(data.r.summary);
  if isfield(data.r,'report'), disp(data.r.report.summary); end
 otherwise
  warndlg('请选择 center_quality.mat、results.mat 或 fusion.mat。'); return
end
show_dir(folder);
end