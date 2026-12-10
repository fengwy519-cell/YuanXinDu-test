function out=create_measurement_output(folder,c)
% Stable, readable output paths. Never overwrite a previous run.
if isempty(c.output_root), root=fullfile(folder,'Results'); else, root=char(c.output_root); end
if ~isfolder(root), [ok,msg]=mkdir(root); assert(ok,msg); end
if numel(c.x_mm)==1
 scope=sprintf('X%+gmm',c.x_mm(1));
else
 scope=sprintf('%dFOV',numel(c.x_mm));
end
method=char(c.method);
if strcmp(method,'centroid') && ~isempty(c.centroid_margin_px)
 method=sprintf('gray_%gpx',c.centroid_margin_px);
end
label=regexprep(strtrim(char(c.run_label)),'[<>:"/\\|?*\s]+','_');
label=regexprep(label,'[. ]+$','');
name=sprintf('%s_%s_%s',datestr(now,'yyyymmdd_HHMMSS'),method,scope);
if ~isempty(label), name=[name '_' label]; end
out=fullfile(root,name); n=1;
while exist(out,'file') || isfolder(out)
 out=fullfile(root,sprintf('%s_%02d',name,n)); n=n+1;
end
[ok,msg]=mkdir(out); assert(ok,msg);
end
