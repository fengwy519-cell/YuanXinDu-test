function paths=review_image_paths(q,root,rawdir)
% Resolve once per session. The CSV is optional, never a prerequisite.
if nargin<3, rawdir=''; end
x=q.config.x_mm(:); paths=cell(numel(x),1);
opt=fullfile(root,'01_ImageOptimization');
[parent,~]=fileparts(root); [folder,container]=fileparts(parent);
manifest=fullfile(opt,'FOV_Manifest.csv');
for f=1:numel(x)
 name=sprintf('X_%g.tif',x(f));
 if ~isempty(rawdir)
  paths{f}=fullfile(rawdir,name); continue
 end
 % A moved experiment may coexist with the original on the same machine.
 if strcmpi(container,'Results') && isfile(fullfile(folder,name))
  paths{f}=fullfile(folder,name);
 elseif isfield(q,'raw_files')&&numel(q.raw_files)>=f
  paths{f}=checked(q.raw_files{f},name);
 end
end
if ~isempty(rawdir), return; end
if any(cellfun(@isempty,paths)) && isfile(manifest)
 % Fixed writer order: FOV, stage X, original TIFF, study. Ignore the header
 % (including BOM or localized labels); %q handles quoted commas in paths.
 fid=fopen(manifest,'rt','n','UTF-8');
 if fid>=0
  closeFile=onCleanup(@()fclose(fid));
  fgetl(fid);
  while true
   line=fgetl(fid); if ~ischar(line), break; end
   try
    v=textscan(line,'%f%f%q%q',1,'Delimiter',',');
    f=v{1};
    if ~isscalar(f)||~ismember(f,1:numel(x))||~isempty(paths{f})|| ...
      ~isscalar(v{2})||v{2}~=x(f)||isempty(v{3}), continue; end
    paths{f}=checked(v{3}{1},sprintf('X_%g.tif',x(f)));
   catch
    % A damaged row must not prevent lookup via the saved study.
    continue
   end
  end
  clear closeFile
 end
end
for f=find(cellfun(@isempty,paths))'
 name=sprintf('X_%g.tif',x(f));
 paths{f}='';
 if isfield(q,'study_paths')&&numel(q.study_paths)>=f
  try
   if isfolder(opt), one=resolve_outer_studies(q.study_paths(f),opt);
   else, one=q.study_paths(f); end
   data=load(one{1},'r');
   if data.r.config.x_mm(1)==x(f)
    paths{f}=checked(data.r.source_file,name);
   end
   clear data
  catch
   % The original Studies folder is optional when moving results.
  end
 end
 if isempty(paths{f})&&isfile(fullfile(root,name)), paths{f}=fullfile(root,name); end
end
end

function path=checked(value,name)
path='';
if isempty(value), return; end
value=char(value); [~,stem,ext]=fileparts(value);
if strcmpi([stem ext],name)&&isfile(value), path=value; end
end
