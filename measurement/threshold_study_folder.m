function [studies,c,out]=threshold_study_folder(folder,c,offsets)
% V0.6.8 all FOVs, all fixed reference patterns, Outer only, no angle fitting.
if nargin<2||isempty(c), c=cfg_raw_measurement(); end
if nargin<1||isempty(folder), folder=uigetdir; if isequal(folder,0), studies={}; out=''; return; end; end
if nargin<3||isempty(offsets), offsets=-2000:500:2000; end
c=strip_retired_circle_options(c); d=cfg_raw_measurement(); for k=fieldnames(d)', if ~isfield(c,k{1}), c.(k{1})=d.(k{1}); end; end
c.method='outer'; [paths,x,c]=threshold_folder_files(folder,c);
name=c; name.method='outer_optimization'; name.run_label=''; project=create_measurement_output(folder,name);
out=fullfile(project,'01_ImageOptimization'); mkdir(out);
studyroot=fullfile(out,'Studies'); mkdir(studyroot); studies=cell(size(paths));
for i=1:numel(paths)
 a=c; a.x_mm=x(i); fd=fullfile(studyroot,measurement_fov_name(i,x(i)));
 fprintf('\nFOV %d/%d | X=%+g mm\n',i,numel(paths),x(i));
 r=outer_center_study(paths{i},a,offsets,fd); studies{i}=fullfile(r.output,'outer_study.mat');
end
manifest=table((1:numel(x))',x(:),string(paths(:)),string(studies(:)),'VariableNames',{'fov','x_mm','raw_file','study_mat'});
writetable(manifest,fullfile(out,'FOV_Manifest.csv')); save(fullfile(out,'study_manifest.mat'),'studies','c','offsets');
end
