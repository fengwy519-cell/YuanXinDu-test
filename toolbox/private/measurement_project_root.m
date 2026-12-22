function root=measurement_project_root(folder)
% Only ascend known stage layouts. Old standalone inputs stay local.
if isempty(folder), folder=pwd; end
[ok,info]=fileattrib(folder); assert(ok&&info.directory,'Invalid input directory');
root=info.Name; [parent,name]=fileparts(root);
if startsWith(name,'ReRank_'), root=parent; [parent,name]=fileparts(root); end
if strcmp(name,'01_ImageOptimization')
 root=parent;
elseif startsWith(name,'Run_')
 [base,stage]=fileparts(parent);
 if strcmp(stage,'02_SingleFOV'), root=base; end
end
end