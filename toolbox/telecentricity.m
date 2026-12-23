function session=telecentricity(input)
%TELECENTRICITY  自动迭代 ESF 解算，复核跨场配对并生成测量报告。
%   s = telecentricity()        选择原始 TIFF 目录。
%   s = telecentricity(folder)  指定原始目录，交互设置采集参数。
%   s = telecentricity(file)    从本流程的单场 results.mat 继续融合。
%   s.report 仅在确认配对并生成全场报告后赋值。
session=struct('results_file','','preview_dir','','fusion_file','', ...
    'fusion_dir','','report','','summary',table());
if nargin==0
    input=uigetdir(pwd,'选择本次扫描的 X_*.tif 目录');
    if isequal(input,0), return; end
end
[found,info]=fileattrib(char(input));
assert(found&&isscalar(info),'请指定一个原图目录或单场 results.mat。');
file=info.Name;
if info.directory
    try
        [paths,x,pages]=scan_files(file);
    catch err
        uiwait(errordlg(err.message,'请检查原始 TIFF','modal'));
        return
    end
    cfg=setup_scan(x,pages);
    if isempty(cfg), return; end
    q=run_esf_scan(file,cfg,paths);
    session.results_file=fullfile(q.output,'results.mat');
    show_dir(q.output); disp(q.single_fov);
    if height(q.single_fov)<2
        fprintf('单视场解算完成。全场融合至少需要两个重叠视场。\n'); return
    end
    if ~proceed('请核对 Summary.png 和 Summary.csv 中的有效图案。','继续跨场融合'), return; end
else
    [~,name,ext]=fileparts(file);
    assert(strcmp([name ext],'results.mat'),'续算请选择 02_SingleFOV 下的 results.mat。');
    data=load(file,'results');
    assert(isfield(data,'results')&&isfield(data.results,'single_fov_version'),'请选择单场 results.mat。');
    q=data.results; q.output=fileparts(file);
    c=q.config;
    assert(all(isfield(c,{'method','esf_tol_px','threshold_method','threshold_offset_dn','reference_offset_dn'}))&& ...
        strcmp(c.method,'esf')&&isfield(c,'esf_seed_mode')&&strcmp(c.esf_seed_mode,'frame_outer')&& ...
        isfield(c,'esf_passes')&&c.esf_passes==10&&c.esf_tol_px==.001&& ...
        strcmp(c.threshold_method,'isodata')&&c.threshold_offset_dn==0&&c.reference_offset_dn==0, ...
        '仅支持自动零偏置、最多 10 轮、停止限 0.001 px 的迭代 ESF 记录。');
    assert(numel(c.x_mm)>=2,'全场融合至少需要两个重叠视场。');
    session.results_file=file;
end
session=confirm_fusion(session,q);
if isempty(session.fusion_file), return; end
d=run_esf_report(session.fusion_file,q);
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
