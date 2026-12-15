function test_measurement_layout()
root=tempname; mkdir(root); guard=onCleanup(@()rmdir(root,'s'));
[~,info]=fileattrib(root); root=info.Name;
stage=fullfile(root,'01_ImageOptimization'); mkdir(stage);
folder=fullfile(stage,'Studies','FOV01'); mkdir(folder);
file=fullfile(folder,'outer_study.mat'); marker=1; save(file,'marker');
rerank=fullfile(stage,'ReRank_01'); mkdir(rerank);
paths=resolve_outer_studies({'D:\old\Studies\FOV01\outer_study.mat'},rerank);
assert(strcmp(paths{1},file));
assert(strcmp(measurement_project_root(rerank),root));
a=measurement_run_dir(root,'02_SingleFOV','Run');
b=measurement_run_dir(root,'02_SingleFOV','Run');
assert(~strcmp(a,b)&&isfolder(a)&&isfolder(b));
assert(strcmp(measurement_project_root(a),root));
other=fullfile(root,'other','Studies','FOV01'); mkdir(other);
copyfile(file,fullfile(other,'outer_study.mat'));
delete(file); failed=false;
try, resolve_outer_studies({fullfile(other,'outer_study.mat')},stage);
catch err, failed=contains(err.message,'Missing local study'); end
assert(failed,'Must not mix in a stale external run');
end