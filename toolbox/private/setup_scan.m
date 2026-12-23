function cfg=setup_scan(x,pages)
% One dialog for the measured stacks. TIFF page counts do not encode Z order.
cfg=[];
defaults=cfg_raw_measurement();
fig=uifigure('Name','相对远心度 · 采集参数','Visible','off','WindowStyle','modal', ...
    'Position',[100 100 710 568],'Resize','off','Color',[.97 .98 .99]);
guard=onCleanup(@()delete(fig));
fig.CloseRequestFcn=@cancel;
movegui(fig,'center');
g=uigridlayout(fig,[13 4],'Padding',[22 16 22 16],'RowSpacing',7,'ColumnSpacing',12);
g.ColumnWidth={'1x','1x','1x','1x'};
g.RowHeight={26,30,22,32,30,54,24,22,32,22,32,'1x',36};

heading=label(1,[1 4],sprintf('%d 个视场    每场 %d 页    X (mm)  %s',numel(x),pages,mat2str(x)));
heading.FontWeight='bold'; heading.Tooltip=heading.Text;
mode=place(uidropdown(g,'Items',{'等间距扫描','自定义坐标'},'ValueChangedFcn',@refresh),2,1);
hint=label(2,[2 4],'');
rangeLabels=[label(3,1,'起点 (mm)') label(3,2,'终点 (mm)') label(3,3,'步长 (mm)')];
label(3,4,'每层帧数');
first=editbox(4,1,num2str(defaults.z_mm(1)));
last=editbox(4,2,num2str(defaults.z_mm(end)));
stride=editbox(4,3,num2str(abs(diff(defaults.z_mm(1:2)))));
frames=editbox(4,4,''); frames.Placeholder='留空自动计算';
positions=place(uitextarea(g,'Value',{''},'Visible','off','ValueChangedFcn',@refresh),[3 4],[1 3]);
feedback=label(5,[1 4],''); feedback.FontWeight='bold';
sequence=place(uitextarea(g,'Editable','off','BackgroundColor',[.93 .96 .98]),6,[1 4]);

section=label(7,[1 4],'相机与图像处理'); section.FontWeight='bold';
label(8,1,'像元尺寸 (μm)'); label(8,2,'U 对应 X 方向'); label(8,3,'V 对应 Y 方向'); label(8,4,'中值滤波');
pixel=editbox(9,1,num2str(defaults.pixel_um));
uSign=direction(2,defaults.R(1,1)); vSign=direction(3,defaults.R(2,2));
filter=place(uidropdown(g,'Items',{'关闭','3 × 3','5 × 5'},'ItemsData',[1 3 5], ...
    'Value',defaults.denoise_median_size,'ValueChangedFcn',@refresh),9,4);
label(10,[1 4],'输出根目录');
output=editbox(11,[1 3],''); output.Placeholder='默认保存到原图目录下的 Results';
place(uibutton(g,'Text','选择目录…','ButtonPushedFcn',@browse),11,4);
note=label(12,[1 4],'请按实际采集顺序核对 Z 坐标和零位页码。页数相符无法确认扫描方向。');
note.WordWrap='on';
place(uibutton(g,'Text','取消','ButtonPushedFcn',@cancel),13,3);
place(uibutton(g,'Text','开始 ESF 定位','FontWeight','bold','FontColor',[1 1 1], ...
    'BackgroundColor',[.04 .34 .46],'ButtonPushedFcn',@accept),13,4);
refresh();
fig.Visible='on';
uiwait(fig);
clear guard

    function h=place(h,row,col)
        h.Layout.Row=row;
        h.Layout.Column=col;
    end

    function h=label(row,col,caption)
        h=place(uilabel(g,'Text',caption,'FontSize',13),row,col);
    end

    function h=editbox(row,col,value)
        h=place(uieditfield(g,'text','Value',value,'ValueChangedFcn',@refresh),row,col);
    end

    function h=direction(col,value)
        h=place(uidropdown(g,'Items',{'同向 (+1)','反向 (−1)'},'ItemsData',[1 -1], ...
            'Value',value,'ValueChangedFcn',@refresh),9,col);
    end

    function browse(~,~)
        folder=uigetdir(pwd,'选择测量结果的保存目录');
        if ~isequal(folder,0), output.Value=folder; end
    end

    function candidate=refresh(varargin)
        candidate=[];
        v.uniform=strcmp(mode.Value,'等间距扫描');
        if v.uniform
            positions.Visible='off';
            set(rangeLabels,'Visible','on');
            set([first last stride],'Visible','on');
            hint.Text='步长填正数。交换起点和终点即可反向扫描。';
        else
            set(rangeLabels,'Visible','off');
            set([first last stride],'Visible','off');
            positions.Visible='on';
            hint.Text='粘贴 Z 坐标 (mm)，支持空格、逗号、分号和换行。';
        end
        v.start=first.Value; v.stop=last.Value; v.step=stride.Value;
        v.positions=positions.Value; v.frames=frames.Value; v.pixel=pixel.Value;
        v.u=uSign.Value; v.v=vSign.Value; v.filter=filter.Value; v.output=output.Value;
        try
            parsed=scan_settings_from_text(v,pages);
        catch err
            feedback.Text=err.message; feedback.FontColor=[.72 .18 .10];
            sequence.Value={'修改参数后，按回车或切换输入框即可更新预览。'};
            return
        end
        parsed.x_mm=x;
        k=find(parsed.z_mm==0); nf=parsed.nframe;
        feedback.Text=sprintf('%d 层 × %d 帧 = %d 页    零位为第 %d 层，第 %d–%d 页', ...
            numel(parsed.z_mm),nf,pages,k,(k-1)*nf+1,k*nf);
        feedback.FontColor=[.03 .35 .28];
        sequence.Value={['Z (mm)    ' strtrim(sprintf('%.12g    ',parsed.z_mm))]};
        candidate=parsed;
    end

    function accept(~,~)
        cfg=refresh();
        if ~isempty(cfg), uiresume(fig); end
    end

    function cancel(~,~)
        cfg=[];
        uiresume(fig);
    end
end
