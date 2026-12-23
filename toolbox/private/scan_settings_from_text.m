function c=scan_settings_from_text(v,pages)
% Build a scan in acquisition order. Never evaluate editable text as MATLAB code.
c=cfg_raw_measurement();
if v.uniform
    a=number(v.start,'起点'); b=number(v.stop,'终点'); step=number(v.step,'步长');
    assert(step>0,'步长请填正数，扫描方向由起点和终点决定。');
    assert(a~=b,'起点与终点不能相同。');
    intervals=abs(b-a)/step;
    n=round(intervals);
    assert(isfinite(n)&&n>=1&&abs(intervals-n)<=32*eps(max(1,intervals)), ...
        '步长无法恰好到达终点，请检查范围和步长。');
    % Bound the allocation by the actual stack size before constructing Z.
    assert(n+1<=floor(pages/2),'%d 页无法容纳 %g 层，每层至少需要 2 帧。',pages,n+1);
    z=linspace(a,b,n+1);
    % Snap only a mathematically sampled zero, not a nearby acquisition.
    k=round(abs(a)/step);
    if min(a,b)<=0 && max(a,b)>=0 && k<=n && abs(abs(a)-k*step)<=32*eps(max(abs(a),step))
        z(k+1)=0;
    end
else
    raw=strtrim(char(strjoin(string(v.positions),' ')));
    assert(~isempty(raw),'请按采集顺序粘贴 Z 坐标。');
    tokens=regexp(raw,'[,，;；\s]+','split');
    z=cellfun(@(s)number(s,'Z 坐标'),tokens);
end
nz=numel(z);
assert(nz>=c.min_z,'当前 %d 层，跨 Z 拟合至少需要 %d 层。',nz,c.min_z);
assert(all(isfinite(z))&&numel(unique(z))==nz,'Z 坐标必须是互不重复的有限数值。');
assert(nnz(z==0)==1,'扫描必须包含 Z = 0 mm，请检查起点和步长或坐标列表。');
if isempty(strtrim(v.frames))
    assert(mod(pages,nz)==0,'%d 页无法均分为 %d 层，请核对 Z 位置或每层帧数。',pages,nz);
    nf=pages/nz;
else
    nf=number(v.frames,'每层帧数');
end
assert(nf>=2&&fix(nf)==nf,'每层帧数须为不小于 2 的整数。');
assert(nz*nf==pages,'%d 层 × %d 帧需要 %d 页，实际为 %d 页。',nz,nf,nz*nf,pages);
p=number(v.pixel,'像元尺寸');
assert(p>0,'像元尺寸必须大于零。');
c.z_mm=z(:)'; c.nframe=nf; c.min_frames=ceil(.8*nf); c.pixel_um=p;
c.R=diag([v.u v.v]); c.denoise_median_size=v.filter;
c.output_root=strtrim(v.output);
end

function x=number(text,label)
text=strrep(strtrim(text),'−','-');
assert(~isempty(regexp(text,'^[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[Ee][+-]?[0-9]+)?$','once')), ...
    '%s 请填写数值。',label);
x=str2double(text);
assert(isfinite(x),'%s 超出数值范围。',label);
end
