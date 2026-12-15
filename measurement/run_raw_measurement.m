function q=run_raw_measurement(folder,c)
% V0.6.2: organized raw workflow, native-pixel TIFF stacks for Fiji review.
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1||isempty(folder), folder=uigetdir; if isequal(folder,0), q=[]; return; end; end
if nargin<2, c=cfg_raw_measurement(); end
c=strip_retired_circle_options(c); d=cfg_raw_measurement(); for k=fieldnames(d)', if ~isfield(c,k{1}), c.(k{1})=d.(k{1}); end; end
if c.denoise_median_size==1, c.export_denoised_stack=false; end
assert(any(strcmp(c.method,{'outer','binary'})),'Choose outer or binary (single method)');
assert(c.nframe>=2&&numel(unique(c.z_mm))==numel(c.z_mm)&&any(c.z_mm==0),'Invalid Z/frame configuration');
% Validate all inputs and TIFF size budgets before starting.
for f=1:numel(c.x_mm)
 src=fullfile(folder,sprintf('X_%g.tif',c.x_mm(f))); info=imfinfo(src);
 assert(numel(info)==numel(c.z_mm)*c.nframe&&all([info.BitDepth]==16),'Unexpected TIFF pages or bit depth');
 H=info(1).Height; W=info(1).Width; assert(all([info.Height]==H&[info.Width]==W),'Inconsistent dimensions');
 bytes=double(H)*W*numel(info); channels=1;
 if c.export_denoised_stack, channels=max(channels,2); end
 if c.export_recognition_stack||c.export_annotated_stack, channels=max(channels,3); end
 assert(bytes*channels<3.8e9,'Stack exceeds classic TIFF size budget; crop Y or disable large diagnostic stack');
end
name=c; name.method=['raw_' c.method]; out=create_measurement_output(folder,name);
work=fullfile(out,'_Working'); md=fullfile(work,'Binary_Stacks'); mkdir(md);
td=fullfile(out,'Tables'); mkdir(td); mkdir(fullfile(out,'FOVs')); thresholds=table();
live=[];
for f=1:numel(c.x_mm)
 filename=sprintf('X_%g.tif',c.x_mm(f)); src=fullfile(folder,filename); dst=fullfile(md,filename); info=imfinfo(src);
 fd=fullfile(out,'FOVs',measurement_fov_name(f,c.x_mm(f))); mkdir(fd);
 den=fullfile(fd,'Denoised.tif'); 
 for j=1:numel(info)
  I=imread(src,j,'Info',info); [B,t,J,t0]=binarize_raw_frame(I,c); z=ceil(j/c.nframe); k=mod(j-1,c.nframe)+1;
  append_page(dst,uint8(B).*255,j);
  if c.export_denoised_stack, append_page(den,J,j); end
  thresholds=[thresholds;table(f,j,c.z_mm(z),k,t0,t,mean(B(:)),'VariableNames',{'fov','page','z','frame','auto_or_fixed_base_DN','threshold_DN','foreground_fraction'})];
  if k==ceil(c.nframe/2)
   make_png=c.export_preprocess_preview&&c.z_mm(z)==0;
   if c.live_preview||make_png
    if c.live_preview
     if isempty(live)||~ishandle(live), live=figure('Color','w','Position',[100 100 1200 420]); end
     fig=live; figure(fig); clf(fig);
    else, fig=figure('Visible','off','Color','w','Position',[100 100 1200 420]); end
    lim=stretchlim(I,[.005 .995])*65535; if lim(2)<=lim(1), lim=[0;65535]; end
    subplot(1,3,1); imshow(I,lim'); title('Raw');
    subplot(1,3,2); imshow(J,lim'); if c.denoise_median_size==1, title('No denoising'); else, title('Denoised'); end
    subplot(1,3,3); imshow(~B); title(sprintf('FOV %d | Z %+.2f | page %d',f,c.z_mm(z),j));
    if make_png, saveas(fig,fullfile(fd,'Preprocess_Reference.png')); end
    if c.live_preview, drawnow; else, close(fig); end
   end
  end
 end
 writetable(thresholds(thresholds.fov==f,:),fullfile(fd,'Frame_Index.csv'));
 fprintf('Binarized FOV %d/%d\n',f,numel(c.x_mm));
end
writetable(thresholds,fullfile(td,'thresholds.csv'));
a=c; a.input_mode='mask'; a.mask_polarity='bright'; a.min_frames=ceil(.8*c.nframe);
a.export_fit_plots=false; a.export_centroid_trajectory=false; a.export_annotated_stack=false; a.export_csv=false; a.export_excel=false; a.export_overlay=true;
q=run_measurement(md,a,fullfile(work,'Measurement'));
% Copy the reference detection image, keep working files until final success.
for f=1:numel(c.x_mm)
 nm=measurement_fov_name(f,c.x_mm(f)); fd=fullfile(out,'FOVs',nm);
 src=fullfile(q.output,'FOVs',nm,'Pattern_Detection.png');
 if isfile(src), [ok,msg]=copyfile(src,fullfile(fd,'Pattern_Detection.png')); assert(ok,msg); end
end
[focus,curves]=estimate_pattern_focus(folder,q);
writetable(curves,fullfile(td,'focus_curves.csv'));
q.focus=focus; q.focus_curves=curves; q.preprocessing_root=out;
if c.export_preprocess_preview
 fig=figure('Visible','off','Color','w'); hold on; grid on;
 for f=1:numel(c.x_mm)
  p=q.patterns(q.patterns.fov==f,:); ff=focus(focus.fov==f,:);
  [ok,ix]=ismember(p.id,ff.id); assert(all(ok),'Focus ID mismatch');
  scatter(p.x,ff.focus_z_mm(ix),25,'filled','DisplayName',sprintf('FOV %d',f));
 end
 xlabel('X (mm)'); ylabel('Estimated best-focus stage Z (mm)'); legend('Location','best');
 saveas(fig,fullfile(out,'Focus_Map.png')); close(fig);
 for f=1:numel(c.x_mm)
  fig=figure('Visible','off','Color','w'); hold on; grid on;
  ids=unique(curves.id(curves.fov==f));
  for id=ids'
   t=curves(curves.fov==f&curves.id==id,:); pk=max(t.score,[],'omitnan');
   if isfinite(pk)&&pk>0, plot(t.z,t.score/pk,'-o','DisplayName',sprintf('P%d',id)); end
  end
  xlabel('Stage Z (mm)'); ylabel('Normalized focus metric'); legend('Location','bestoutside');
  saveas(fig,fullfile(out,'FOVs',measurement_fov_name(f,c.x_mm(f)),'Focus_Curves.png')); close(fig);
 end
end
% Final result and fit plots at root/per-FOV, not a nested second run.
q=refine_measurement(q,c.refine,focus,out);
for f=1:numel(c.x_mm)
 nm=measurement_fov_name(f,c.x_mm(f)); fd=fullfile(out,'FOVs',nm);
 src=fullfile(md,sprintf('X_%g.tif',c.x_mm(f)));
 if c.export_recognition_stack||c.export_annotated_stack
  export_recognition_stack(src,fullfile(fd,'Recognition.tif'),q,f);
 end
 % Copy instead of move to preserve recoverability until all exports succeed.
 [ok,msg]=copyfile(src,fullfile(fd,'Binary.tif')); assert(ok,msg);
end
% All final results and TIFFs exist; only our private staging subtree is removed.
[ok,msg]=rmdir(work,'s'); if ~ok, warning('%s',msg); end
fprintf('Raw workflow root: %s\n',out);
end
function append_page(path,I,j)
if j==1, imwrite(I,path,'Compression','lzw');
else, imwrite(I,path,'WriteMode','append','Compression','lzw'); end
end
