function [rows,brief]=review_pattern_gates(p,c)
% Use saved single-FOV values, including the k=2 residual gate.
if ismember('U_x_residual',p.Properties.VariableNames)
 ux=p.U_x_residual; uy=p.U_y_residual;
else
 ux=2*p.u_x_residual; uy=2*p.u_y_residual;
end
title={'纳入拟合的 Z 数量';'最大帧间 SD · U';'最大帧间 SD · V';'轨迹拟合 RMS · U'; ...
 '轨迹拟合 RMS · V';'残差扩展不确定度 · X';'残差扩展不确定度 · Y'};
unit={'个';'px';'px';'px';'px';'mrad (k=2)';'mrad (k=2)'};
x=[p.nz;p.max_sd_u;p.max_sd_v;p.rms_u;p.rms_v;ux;uy];
limit=[c.min_z;c.max_frame_sd_px;c.max_frame_sd_px;c.max_resid_px;c.max_resid_px; ...
 c.max_residual_U_mrad;c.max_residual_U_mrad];
bad=x>limit; bad(1)=x(1)<limit(1);
status=repmat("通过",7,1); status(bad)="超限"; status(~isfinite(x))="无法估计";
if bad(1), status(1)="数量不足"; end
rule=compose("≤ %g",limit); rule(1)=compose("≥ %g",limit(1));
values=review_numbers(x);
% Avoid displaying an apparently equal rounded value alongside a failure.
near=find(bad & round(x,5)==limit);
for j=near'
 values{j}=sprintf('%.16g',x(j));
end
rows=[title values cellstr(rule) unit cellstr(status)];
brief='单场通过';
if ~p.ok
 short=["Z 不足";"SD-U";"SD-V";"RMS-U";"RMS-V";"U-X";"U-Y"];
 brief=char(strjoin(short(bad),'、'));
 if isempty(brief), brief='单场未通过'; end
end
end
