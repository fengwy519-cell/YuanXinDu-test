function a=optimize_threshold_folder(folder,c,offsets)
% V0.6.8: Outer-only image-domain algorithm selection, all FOVs and patterns.
a=[];
if nargin<2||isempty(c), c=cfg_raw_measurement(); end
if nargin<1||isempty(folder), folder=uigetdir(pwd,'Select raw TIFF folder'); if isequal(folder,0), return; end; end
if nargin<3||isempty(offsets), offsets=-2000:500:2000; end
[c,offsets,ok]=threshold_lab(folder,c,offsets); if ~ok, return; end
[studies,c,out]=threshold_study_folder(folder,c,offsets);
a=rank_center_quality(studies,c,out);
a.study_paths=studies; a.acquisition_cfg=c; a.scan_offsets=offsets;
save(fullfile(a.output,'center_quality.mat'),'a','-v7.3');
fprintf('All-FOV Outer optimization output: %s\n',a.output);
end
