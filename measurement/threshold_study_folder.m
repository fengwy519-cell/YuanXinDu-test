function [studies,c,out]=threshold_study_folder(folder,c,offsets)
% All FOVs, all reference patterns, no manual selection. Return MAT paths.
if nargin<2||isempty(c), c=cfg_raw_measurement(); end
if nargin<1||isempty(folder), folder=uigetdir; if isequal(folder,0), studies={}; out=''; return; end; end
if nargin<3||isempty(offsets), offsets=-2000:500:2000; end
[paths,x,c]=threshold_folder_files(folder,c);
name=c; name.method='threshold_optimization'; name.run_label=''; out=create_measurement_output(folder,name);
studyroot=fullfile(out,'Studies'); mkdir(studyroot); studies=cell(size(paths));
for i=1:numel(paths)
 a=c; a.x_mm=x(i); a.export_excel=false; % per-FOV raw MAT/CSV audit; unified Excel later
 fd=fullfile(studyroot,measurement_fov_name(i,x(i)));
 fprintf('\nFOV %d/%d | X=%+g mm\n',i,numel(paths),x(i));
 r=threshold_study(paths{i},a,[],offsets,fd);
 studies{i}=fullfile(r.output,'threshold_study.mat');
end
manifest=table((1:numel(x))',x(:),string(paths(:)),string(studies(:)),'VariableNames',{'fov','x_mm','raw_file','study_mat'});
writetable(manifest,fullfile(out,'FOV_Manifest.csv'));
save(fullfile(out,'study_manifest.mat'),'studies','c','offsets');
end
