function file=build_toolbox()
%BUILD_TOOLBOX  Package only the public entry and its private dependencies.
root=fileparts(mfilename('fullpath'));
src=fullfile(root,'toolbox');
id='c4a4e6c6-dc27-4e5c-9412-bdef1bff52ec';
opts=matlab.addons.toolbox.ToolboxOptions(src,id);
opts.ToolboxName='Camera Telecentricity';
opts.ToolboxVersion='1.2.0';
opts.Summary='相机法多视场相对远心度解算与 ESF 不确定度报告';
opts.ToolboxMatlabPath={src};
file=fullfile(root,'CameraTelecentricity.mltbx');
opts.OutputFile=file;
matlab.addons.toolbox.packageToolbox(opts);
assert(isfile(file),'未找到生成的工具箱。');
fprintf('已生成 %s\n',file);
end
