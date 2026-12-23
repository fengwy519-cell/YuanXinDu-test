function root=measurement_project_root(folder)
% Resume alongside the single-field stage, even after moving the project.
[ok,info]=fileattrib(folder); assert(ok&&info.directory,'Invalid input directory');
root=info.Name; [parent,name]=fileparts(root);
[base,stage]=fileparts(parent);
if startsWith(name,'Run_')&&strcmp(stage,'02_SingleFOV'), root=base; end
end
