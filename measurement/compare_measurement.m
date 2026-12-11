function results=compare_measurement(folder,c)
% Run algorithms on identical detection IDs; no automatic winner or fallback.
d=cfg_measurement(); for key=fieldnames(d)', k=key{1}; if ~isfield(c,k), c.(k)=d.(k); end; end
if strcmp(c.input_mode,'mask')
 assert(all(ismember(c.compare_methods,{'binary','outer'})) && isempty(c.compare_margins_px),'Mask comparison requires binary/outer and empty margin sweep');
end
methods=c.compare_methods; tags=methods; margins=nan(size(methods));
for m=c.compare_margins_px(:)'
 methods{end+1}='centroid'; tags{end+1}=sprintf('gray_%gpx',m); margins(end+1)=m;
end
assert(~isempty(methods),'No comparison methods');
assert(numel(unique(tags))==numel(tags),'Duplicate comparison method labels');
out=create_measurement_output(folder,c); mkdir(fullfile(out,'Methods')); mkdir(fullfile(out,'FOVs'));
fprintf('Comparison output: %s\n',out);
for f=1:numel(c.x_mm), mkdir(fullfile(out,'FOVs',measurement_fov_name(f,c.x_mm(f)))); end
runs=cell(size(methods)); S=table(); P=table(); Z=table(); F=table();
for j=1:numel(methods)
 a=c; a.method=methods{j}; a.centroid_margin_px=[];
 if isfinite(margins(j)), a.centroid_margin_px=margins(j); end
 if j>1, a.fixed_patterns=runs{1}.detected; a.review=false; end
 a.export_excel=false; a.export_csv=false; a.export_fit_plots=false; a.export_centroid_trajectory=false;
 a.export_overlay=(j==1 && c.export_overlay); a.export_annotated_stack=false;
 tic; q=run_measurement(folder,a,fullfile(out,'Methods',tags{j})); elapsed=toc;
 if j==1 && c.export_overlay
  for f=1:numel(c.x_mm)
   name=measurement_fov_name(f,c.x_mm(f));
   src=fullfile(q.output,'FOVs',name,'Pattern_Detection.png');
   if isfile(src), copyfile(src,fullfile(out,'FOVs',name,'Pattern_Detection.png')); end
  end
 end
 runs{j}=q; label=string(tags{j});
 t=q.patterns; t.method=repmat(label,height(t),1); P=[P;t];
 z=q.zstats; z.method=repmat(label,height(z),1); Z=[Z;z];
 f=q.frames; f.method=repmat(label,height(f),1); F=[F;f];
 s=q.relative;
 S=[S;table(label,elapsed,mean(f.ok),height(q.valid),height(t),s.x,s.y,s.xy, ...
 'VariableNames',{'method','seconds','valid_frame_fraction','valid_patterns','detected_patterns','relative_x','relative_y','relative_xy'})];
end
% Compare tilt on identical accepted physical observations, not differing QC subsets.
common=runs{1}.valid(:,{'fov','id'});
for j=2:numel(runs), common=innerjoin(common,runs{j}.valid(:,{'fov','id'}),'Keys',{'fov','id'}); end
S.common_patterns=repmat(height(common),height(S),1); S.common_relative_xy=nan(height(S),1);
for j=1:numel(runs)
 t=innerjoin(common,runs{j}.valid,'Keys',{'fov','id'}); s=calc_relative_theta(t); S.common_relative_xy(j)=s.xy;
end
% Per-pattern cross-method differences, with centroid reference where available.
ref_method=string(tags{1}); if any(P.method=="centroid"), ref_method="centroid"; end
A=P(P.method==ref_method,{'fov','id','tx','ty','ok'});
A.Properties.VariableNames={'fov','id','tx_ref','ty_ref','ok_ref'};
D=innerjoin(P,A,'Keys',{'fov','id'});
D.reference_method=repmat(ref_method,height(D),1);
D.delta_tx=D.tx-D.tx_ref; D.delta_ty=D.ty-D.ty_ref;
D.delta_vector=hypot(D.delta_tx,D.delta_ty);
bad=~D.ok | ~D.ok_ref; D.delta_tx(bad)=NaN; D.delta_ty(bad)=NaN; D.delta_vector(bad)=NaN;
% Per-method repeatability and fit residual on valid points.
S.mean_sd_u=nan(height(S),1); S.mean_sd_v=S.mean_sd_u; S.mean_rms_u=S.mean_sd_u; S.mean_rms_v=S.mean_sd_u;
for j=1:height(S)
 z=Z(Z.method==S.method(j),:); t=P(P.method==S.method(j)&P.ok,:);
 S.mean_sd_u(j)=mean(z.sd_u,'omitnan'); S.mean_sd_v(j)=mean(z.sd_v,'omitnan');
 S.mean_rms_u(j)=mean(t.rms_u,'omitnan'); S.mean_rms_v(j)=mean(t.rms_v,'omitnan');
end
results=struct('output',out,'summary',S,'patterns',P,'zstats',Z,'frames',F,'differences',D,'common',common,'runs',{runs});
save(fullfile(out,'comparison.mat'),'results','-v7.3');
if c.export_csv
 writetable(S,fullfile(out,'algorithm_summary.csv')); writetable(P,fullfile(out,'patterns.csv'));
 writetable(Z,fullfile(out,'zstats.csv')); writetable(F,fullfile(out,'frames.csv')); writetable(D,fullfile(out,'differences.csv'));
end
if c.export_excel
 x=fullfile(out,'algorithm_comparison.xlsx'); writetable(S,x,'Sheet','Summary'); writetable(P,x,'Sheet','Patterns');
 writetable(Z,x,'Sheet','ZStats'); writetable(D,x,'Sheet','Differences');
 if height(F)<1048576, writetable(F,x,'Sheet','Frames'); end
end
if c.export_fit_plots
 keys=unique(P(:,{'fov','id'}),'rows');
 for i=1:height(keys)
  fig=figure('Visible','off','Color','w'); 
  for axisid=1:2
   subplot(2,1,axisid); hold on; grid on;
   for j=1:numel(tags)
    z=Z(Z.fov==keys.fov(i)&Z.id==keys.id(i)&Z.method==string(tags{j}),:);
    z=sortrows(z,'z'); if axisid==1, v=z.u; else, v=z.v; end
    origin=v(z.z==0); if isempty(origin)||~isfinite(origin), continue; end
    plot(z.z,v-origin,'-o','DisplayName',tags{j});
   end
   xlabel('Z (mm)'); if axisid==1, ylabel('Delta u (px)'); else, ylabel('Delta v (px)'); end
   legend('show','Interpreter','none','Location','best');
  end
  f=keys.fov(i); pdir=fullfile(out,'FOVs',measurement_fov_name(f,c.x_mm(f)),'Pattern_Comparison');
  if ~isfolder(pdir), mkdir(pdir); end
  saveas(fig,fullfile(pdir,sprintf('Pattern_%03d_compare.png',keys.id(i)))); close(fig);
 end
end
if c.export_annotated_stack, export_comparison_stack(folder,out,c,runs,tags); end
disp(S); fprintf('Comparison output: %s\n',out);
end
