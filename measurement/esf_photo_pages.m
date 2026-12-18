function out=esf_photo_pages(d)
% Export compact transcripts from an existing V0.9.10 archive. No refit.
out='';
if nargin==0 || isempty(d)
 [fn,base]=uigetfile('esf_report.mat','选择 09_ESFReport 中的 esf_report.mat');
 if isequal(fn,0), return; end
 a=load(fullfile(base,fn),'d'); d=a.d;
else
 base=d.output;
end
assert(isfield(d,'Joint') && ismember('swap_shift_mrad',d.Pairs.Properties.VariableNames), ...
 '需要含接缝复核的 V0.9.10 结果。');
S=d.Summary; P=d.Points; M=d.Pairs; B=d.Bias; O=d.Observations;
out=measurement_run_dir(base,'PhotoPages','Run');
[f,ax]=canvas('采集与解算参数    |    角度 mrad，长度 mm'); guard=onCleanup(@()close(f));
line1=sprintf('V%s     T %.8f     u %.8f     U %.8f     全场均值 X / Y  %+.7f / %+.7f', ...
 d.version,S.relative_xy_mrad,S.u_cond_mrad,S.U_cond_k2_mrad,S.mean_x_mrad,S.mean_y_mrad);
put(ax,.035,.866,line1,17);
put(ax,.035,.801,sprintf('模拟 %d 次    种子 %g    重放最大差 %.3g    参考视场 F%d    代表点 %d    配对 %d', ...
 S.draws,S.seed,S.replay_max_error_mrad,d.Reference.reference_fov(1),height(P),height(M)),16);
put(ax,.035,.736,params(d.config,{'pixel_um','nframe','R','denoise_median_size'}),15);
put(ax,.035,.671,params(d.config,{'threshold_method','threshold_offset_dn','threshold_fixed_dn'}),15);
put(ax,.035,.606,params(d.thresholds,{'min_frames','min_z','max_resid_px','max_frame_sd_px','max_residual_U_mrad'}),14);
put(ax,.035,.541,['Z (mm)    ' mat2str(d.extent_z(:)',6)],15);
x=[.04 .16 .31 .44 .56 .76];
row(ax,x,.468,{'视场','平台 X','观测数','通过数','X 偏置','Y 偏置'},16);
for i=1:height(B)
 k=O.fov==B.fov(i);
 row(ax,x,.468-i*.42/height(B),{sprintf('F%d',B.fov(i)),num2str(B.stage_x_mm(i),9), ...
  num2str(nnz(k)),num2str(nnz(O.ok(k))),sprintf('%+.7f',B.bias_x(i)),sprintf('%+.7f',B.bias_y(i))},16);
end
export_measurement_png(f,fullfile(out,'01_Config.png')); clear guard
for mode=1:2
 if mode==1
  n=height(P); cap=20; name='Points'; title1='代表点    |    X、Y 为 mm，去均值倾角与扩展不确定度为 mrad（k = 2）';
  labels={'F/ID','类','X','Y','倾角 X','倾角 Y','U X','U Y'};
  dx=[0 .042 .069 .133 .19 .263 .336 .404];
 else
  n=height(M); cap=15; name='Pairs'; title1='接缝配对    |    去均值残差 A − B，退出与切换为相对主结果的有符号 ΔT（mrad）';
  labels={'编号','A','B','代表','残差 X','残差 Y','退出','切换'};
  dx=[0 .039 .082 .125 .17 .248 .326 .404];
 end
 pages=ceil(n/(2*cap));
 for page=1:pages
  [f,ax]=canvas(sprintf('%s      %d / %d',title1,page,pages)); guard=onCleanup(@()close(f));
  for col=0:1
   x=.015+.5*col+dx; row(ax,x,.88,labels,14);
   for j=1:cap
    i=(page-1)*2*cap+col*cap+j; if i>n, break; end
    if mode==1
     a=P(i,:); cells={sprintf('%d/%d',a.fov,a.id),char(string(a.type)),sprintf('%.4f',a.x),sprintf('%.4f',a.y), ...
      fmt(a.rel_tx),fmt(a.rel_ty),sprintf('%.5f',2*a.u_rel_x_mrad),sprintf('%.5f',2*a.u_rel_y_mrad)};
    else
     a=M(i,:); rep='-';
     if a.representative_obs==a.obs_a, rep='A'; elseif a.representative_obs==a.obs_b, rep='B'; end
     cells={num2str(a.match_id),sprintf('%d/%d',a.fov_a,a.id_a),sprintf('%d/%d',a.fov_b,a.id_b), ...
      rep,fmt(a.res_x_mrad),fmt(a.res_y_mrad),fmt(a.omit_shift_mrad),fmt(a.swap_shift_mrad)};
    end
    row(ax,x,.88-.84*j/cap,cells,13);
   end
  end
  export_measurement_png(f,fullfile(out,sprintf('%02d_%s_%02d.png',mode+1,name,page))); clear guard
 end
end
fprintf('照片页已保存至 %s\n',out);
if ispc, winopen(out); end
end

function t=params(s,keys)
v=cell(size(keys));
for i=1:numel(keys)
 k=keys{i}; value='--';
 if isfield(s,k) && ~isempty(s.(k))
  a=s.(k); if isnumeric(a)||islogical(a), value=mat2str(a,8); else, value=char(string(a)); end
 end
 v{i}=[k '=' value];
end
t=strjoin(v,'     ');
end

function [f,ax]=canvas(t)
f=figure('Visible','off','Color','w','Units','pixels','Position',[20 20 1800 1050]);
measurement_plot_style(f);
ax=axes('Parent',f,'Position',[0 0 1 1],'Visible','off','XLim',[0 1],'YLim',[0 1]);
hold(ax,'on'); put(ax,.015,.955,t,20);
end

function row(ax,x,y,cells,sz)
for j=1:numel(x), put(ax,x(j),y,cells{j},sz); end
end

function put(ax,x,y,t,sz)
text(ax,x,y,t,'Interpreter','none','FontSize',sz,'Color',[.04 .16 .26]);
end

function s=fmt(x)
s=sprintf('%+.5f',x);
end
