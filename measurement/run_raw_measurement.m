function q=run_raw_measurement(folder,c)
% End-to-end raw grayscale -> binary TIFF -> existing estimator -> focus/QC.
here=fileparts(mfilename('fullpath')); addpath(here);
if nargin<1||isempty(folder), folder=uigetdir; if isequal(folder,0), q=[]; return; end; end
if nargin<2, c=cfg_raw_measurement(); end
d=cfg_raw_measurement(); for k=fieldnames(d)', if ~isfield(c,k{1}), c.(k{1})=d.(k{1}); end; end
assert(any(strcmp(c.method,{'outer','binary'})),'Choose outer or binary (single method)');
assert(c.nframe>=2&&numel(unique(c.z_mm))==numel(c.z_mm)&&any(c.z_mm==0),'Invalid Z/frame configuration');
name=c; name.method=['raw_' c.method]; out=create_measurement_output(folder,name);
md=fullfile(out,'Binary_Stacks'); mkdir(md); thresholds=table();
for f=1:numel(c.x_mm)
 filename=sprintf('X_%g.tif',c.x_mm(f)); src=fullfile(folder,filename); dst=fullfile(md,filename); info=imfinfo(src);
 assert(numel(info)==numel(c.z_mm)*c.nframe&&all([info.BitDepth]==16),'Unexpected TIFF pages or bit depth');
 assert(double(info(1).Height)*info(1).Width*numel(info)<3.8e9,'Binary TIFF exceeds classic TIFF budget');
 prev=fullfile(out,'Preprocess_Preview',measurement_fov_name(f,c.x_mm(f))); if c.export_preprocess_preview, mkdir(prev); end
 for j=1:numel(info)
  I=imread(src,j,'Info',info); [B,t,J]=binarize_raw_frame(I,c); z=ceil(j/c.nframe); k=mod(j-1,c.nframe)+1;
  if j==1, imwrite(uint8(B).*255,dst,'Compression','lzw'); else, imwrite(uint8(B).*255,dst,'WriteMode','append','Compression','lzw'); end
  thresholds=[thresholds;table(f,c.z_mm(z),k,t,mean(B(:)),'VariableNames',{'fov','z','frame','threshold_DN','foreground_fraction'})];
  if c.export_preprocess_preview&&k==ceil(c.nframe/2)
   fig=figure('Visible','off','Color','w','Position',[100 100 1200 420]);
   lim=stretchlim(I,[.005 .995])*65535; if lim(2)<=lim(1), lim=[0;65535]; end
   subplot(1,3,1); imshow(I,lim'); title('Raw');
   subplot(1,3,2); imshow(J,lim'); title('Denoised');
   subplot(1,3,3); imshow(~B); title(sprintf('Mask | threshold %.0f DN',t));
   saveas(fig,fullfile(prev,sprintf('Z_%+gmm.png',c.z_mm(z)))); close(fig);
  end
 end
 fprintf('Binarized FOV %d/%d\n',f,numel(c.x_mm));
end
writetable(thresholds,fullfile(out,'thresholds.csv'));
a=c; a.input_mode='mask'; a.mask_polarity='bright'; a.min_frames=ceil(.8*c.nframe);
a.export_fit_plots=false; a.export_centroid_trajectory=false;
q=run_measurement(md,a,fullfile(out,'Measurement'));
[focus,curves]=estimate_pattern_focus(folder,q);
writetable(focus,fullfile(out,'focus.csv')); writetable(curves,fullfile(out,'focus_curves.csv'));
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
  saveas(fig,fullfile(out,sprintf('FOV_%02d_Focus_Curves.png',f))); close(fig);
 end
end
q=refine_measurement(q,c.refine,focus);
fprintf('Raw workflow root: %s\n',out);
end
