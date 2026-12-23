function c=scan_settings_from_text(values)
% Parse only numbers. Do not evaluate MATLAB expressions from dialog inputs.
c=cfg_raw_measurement();
z=vector(values{1}); nf=vector(values{2}); p=vector(values{3}); sign_uv=vector(values{4});
assert(numel(z)>=c.min_z&&numel(unique(z))==numel(z)&&nnz(z==0)==1, ...
 'Z 位置至少 7 个，不能重复，且须包含一个零位。');
assert(isscalar(nf)&&nf>=2&&fix(nf)==nf,'每个 Z 的帧数须为不小于 2 的整数。');
assert(isscalar(p)&&p>0,'像元尺寸须为正数。');
assert(numel(sign_uv)==2&&all(abs(sign_uv)==1),'U、V 方向各填 1 或 -1。');
c.z_mm=z; c.nframe=nf; c.min_frames=ceil(.8*nf); c.pixel_um=p; c.R=diag(sign_uv);
c.output_root=strtrim(values{5});
if numel(values)>=6
 n=vector(values{6});
 assert(isscalar(n)&&ismember(n,[1 3 5]),'中值滤波窗口须为 1、3 或 5。');
 c.denoise_median_size=n;
end
end

function v=vector(s)
v=str2double(regexp(strtrim(s),'[,，\s]+','split'));
assert(isreal(v)&&all(isfinite(v))&&~isempty(v),'请用空格分隔数值，不支持表达式。');
end