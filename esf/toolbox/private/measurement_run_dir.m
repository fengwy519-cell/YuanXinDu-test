function out=measurement_run_dir(root,stage,label)
parent=fullfile(root,stage);
if ~isfolder(parent), [ok,msg]=mkdir(parent); assert(ok,'%s',msg); end
stem=[label '_' datestr(now,'yyyymmdd_HHMMSS')];
for j=0:999
 name=stem; if j>0, name=sprintf('%s_%03d',stem,j); end
 out=fullfile(parent,name);
 if isfolder(out)||isfile(out), continue; end
 [ok,msg,id]=mkdir(out);
 if ok&&isempty(id), return; end
 if ~isfolder(out), error('Cannot create run directory: %s',msg); end
end
error('Cannot allocate new run directory');
end