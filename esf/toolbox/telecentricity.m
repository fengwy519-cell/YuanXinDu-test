function session=telecentricity(input,fusionFile)
%TELECENTRICITY  相机法全视场相对远心度测量。
%   s = telecentricity()            新建实验、继续计算或复核图案。
%   s = telecentricity(folder)      从 X_*.tif 目录开始，交互设置采集参数。
%   s = telecentricity(file)        传入 center_quality.mat、results.mat、
%                                  fusion.mat、locator_cache.mat 或 locator.mat。
%   a = telecentricity('convergence',s.fusion_file)  比较五种停止条件。
%   a = telecentricity('audit',s.fusion_file)  比较三个粗定位偏置及两种 ESF 方案。
%   telecentricity('selftest')      使用合成数据检查本工具箱。
%   s.report 为最终 HTML 路径。取消、单场或未通过核验时此字段为空。
session=struct('quality_file','','results_file','','preview_dir','', ...
    'fusion_file','','fusion_dir','','outer_dir','','locator_file','','report','','summary',table());
if nargin==2
    assert(any(string(input)==["audit" "convergence"]),'第二个参数仅供专项检查使用');
    session=esf_stability(fusionFile,string(input)=="convergence");
    if ~isempty(session), show_dir(session.output); end
    return
end
if nargin==0
    options={'新实验  |  从原始 TIFF 解算至 ESF 报告', ...
        '继续解算  |  选择已保存的 MAT 文件', ...
        '图案复核  |  查看逐帧定位、轨迹与图案取舍', ...
        '阈值稳定性检查  |  比较单次和迭代 ESF（需原图）', ...
        '迭代收敛检查  |  比较 3、5、10 轮与三档收敛限'};
    [mode,ok]=listdlg('Name','相对远心度测量','PromptString','选择操作', ...
        'ListString',options,'SelectionMode','single','ListSize',[460 165], ...
        'OKString','开始','CancelString','取消');
    if ~ok, return; end
    switch mode
        case 1
            input=uigetdir(pwd,'选择本次扫描的 X_*.tif 目录');
            if isequal(input,0), return; end
        case 2
            [name,folder]=uigetfile('center_quality.mat;results.mat;fusion.mat;locator_cache.mat;locator.mat', ...
                '选择单场、确认融合、ESF 定位记录或旧版缓存');
            if isequal(name,0), return; end
            input=fullfile(folder,name);
        case {4,5}
            [name,folder]=uigetfile('fusion.mat','选择 V1.2 或更新版本的 Confirm_*/fusion.mat');
            if isequal(name,0), return; end
            session=esf_stability(fullfile(folder,name),mode==5);
            if ~isempty(session), show_dir(session.output); end
            return
        case 3
            review_field_patterns();
            return
    end
elseif isequal(string(input),"selftest")
    toolbox_selftest();
    return
end

[found,info]=fileattrib(char(input));
assert(found&&isscalar(info),'请指定一个原图目录或已保存的 MAT 文件。');
file=info.Name;
if info.directory
    cfg=setup_scan(file);
    if isempty(cfg), return; end
    q=run_esf_scan(file,cfg);
    newSolution=true;
else
    [~,name,ext]=fileparts(file);
    assert(strcmp(ext,'.mat'),'请选择 MAT 文件。');
    newSolution=false;
    switch name
        case 'center_quality'
            % Archived outer-circle studies only.
            session.quality_file=file;
            q=run_single_fov(file,cfg_single_fov());
            newSolution=true;
        case 'results'
            session.results_file=file;
            data=load(file,'results');
            assert(isfield(data,'results')&&isfield(data.results,'single_fov_version'),'请选择单场 results.mat');
            q=data.results; q.output=fileparts(file);
            assert(numel(q.config.x_mm)>=2,'全场融合至少需要两个重叠视场。');
        case 'fusion'
            session.fusion_file=file;
        case 'locator_cache'
            % Resume without TIFF reads.
        case 'locator'
            session.locator_file=file;
        otherwise
            error('不支持此文件。请选择 center_quality、results、fusion、locator_cache 或 locator 的 MAT 文件。');
    end
end
if newSolution
    session.results_file=fullfile(q.output,'results.mat');
    show_dir(q.output); disp(q.single_fov);
    if height(q.single_fov)<2
        fprintf('单视场解算完成。全场融合至少需要两个重叠视场。\n'); return
    end
    if ~proceed('请核对 Summary.png 和 Summary.csv 中的有效图案。','继续跨场融合'), return; end
end
if ~isempty(session.results_file)
    session=confirm_fusion(session,q);
    if isempty(session.fusion_file), return; end
    file=session.fusion_file;
    clear data q
end
if isempty(session.locator_file)
    s=run_locator_study(file);
    if isempty(s), return; end
    session.locator_file=fullfile(s.output,'locator.mat');
    if ~s.Summary.valid(end)
        show_dir(s.output);
        warndlg(['ESF 融合未通过。请检查 Summary.csv 和 Seams.csv。' char(s.Summary.reason(end))]);
        return
    end
    clear s
end
d=run_esf_report(session.locator_file);
session.summary=d.Summary;
session.report=fullfile(d.output,'Report.html');
fprintf('ESF 报告  %s\n',session.report);
show_dir(d.output);
end

function session=confirm_fusion(session,q)
fc=cfg_field_fusion();
assert(numel(unique(q.coverage.width_px))==1,'各场图像宽度须一致。');
fc.cross.sensor_size_px(1)=q.coverage.width_px(1);
if ~isfield(q.config,'crop_y_start_px')||isempty(q.config.crop_y_start_px)
    assert(numel(unique(q.coverage.height_px))==1,'请使用相同的 Y 裁切。');
    fc.cross.sensor_size_px(2)=q.coverage.height_px(1);
end
preview=run_field_fusion(q,fc);
session.preview_dir=preview.output; show_dir(preview.output);
if ~fusion_review_allowed(preview)
    warndlg('未通过融合预检。请核查 Overlap.csv、Match_Map.png、有效图案及共同 Z 层。'); return
end
msg=sprintf(['请核对 Match_Map.png 和 Overlap_Consistency.png。\n' ...
    '%d 个视场，%d 对图案参与偏置估计，去重后 %d 点。\n' ...
    '请确认每对图案来自同一物理位置，确认后保存融合结果并生成报告。'], ...
    numel(q.config.x_mm),sum(preview.edges.n_fit),height(preview.candidate));
if ~proceed(msg,'确认配对并解算'), return; end
fc.confirmed=true;
r=run_field_fusion(q,fc);
if ~r.summary.ready
    show_dir(r.output); warndlg('融合未通过，请检查 FusionSummary.csv。'); return
end
session.fusion_file=fullfile(r.output,'fusion.mat');
session.fusion_dir=r.final_output;
if strcmp(q.config.method,'outer'), session.outer_dir=r.final_output; end
fprintf('已保存融合记录  %s\n',session.fusion_file);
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
items={'220 页 · 自动迭代 ESF（11 层 × 20 帧，含第二批实测）', ...
 '220 页 · 复现 V1.2 第二批（单次 ESF，IsoData −500 DN）', ...
 '90 页：9 个 Z，每个 10 帧，-2 至 +2 mm','330 页：11 个 Z，每个 30 帧，-2.5 至 +2.5 mm','自定义 Z 坐标和帧数'};
[m,ok]=listdlg('Name','采集方案','PromptString','按实际采集记录选择，下一步可修改顺序', ...
 'SelectionMode','single','ListString',items,'ListSize',[470 145]);
if ~ok, return; end
z11='-2.5 -2 -1.5 -1 -0.5 0 0.5 1 1.5 2 2.5';
z={z11,z11,'-2 -1.5 -1 -0.5 0 0.5 1 1.5 2',z11,''};
nf={'20','20','10','30',''}; filters={'5','5','1','1','1'};
values={z{m},nf{m},'6.5','-1 1','',filters{m}};
while true
 values=inputdlg({'按采集顺序填写 Z 坐标 (mm)，以空格分隔','每个 Z 连续采集的帧数', ...
  '像元尺寸 (μm)','U、V 方向符号（分别对应 X、Y）','输出根目录（留空使用原图目录下的 Results）', ...
  '中值滤波窗口（1 关闭，3 或 5）'}, ...
  '采集参数',[1 70],values);
 if isempty(values), return; end
 try
  candidate=scan_settings_from_text(values);
  candidate.batch2_preset=(m==2);
  [paths,x,candidate]=scan_files(folder,candidate);
 catch err
  uiwait(errordlg(err.message,'请检查采集参数及文件命名','modal')); continue
 end
 disp(paths(:)); k=find(candidate.z_mm==0);
 msg=sprintf(['共 %d 个视场，X (mm) = %s\nZ (mm) = %s\n每个文件 %d 页，Z=0 为第 %d 至 %d 页。\n' ...
  '请核对视场数量及实际扫描顺序，页数不能验证顺序。'],numel(x),mat2str(x),mat2str(candidate.z_mm), ...
  numel(candidate.z_mm)*candidate.nframe,(k-1)*candidate.nframe+1,k*candidate.nframe);
 if candidate.batch2_preset
  msg=[msg sprintf('\n复现第二批：单次 ESF，IsoData −500 DN')];
 else
  msg=[msg sprintf('\n自动定位：IsoData +0 DN，ESF 最多 %d 轮，收敛限 %.4g px', ...
   candidate.esf_passes,candidate.esf_tol_px)];
 end
 answer=questdlg(msg,'核对采集顺序','开始 ESF 定位','修改参数','退出','开始 ESF 定位');
 if strcmp(answer,'开始 ESF 定位'), cfg=candidate; return; end
 if ~strcmp(answer,'修改参数'), return; end
end
end
