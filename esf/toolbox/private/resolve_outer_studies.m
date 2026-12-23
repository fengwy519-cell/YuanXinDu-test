function paths=resolve_outer_studies(paths,folder)
% Recover the portable Studies/... suffix, even for a Windows path on Unix.
if isempty(folder), folder=pwd; end
[ok,info]=fileattrib(folder); assert(ok&&info.directory,'Invalid study root');
base=info.Name; [parent,name]=fileparts(base);
if startsWith(name,'ReRank_'), base=parent; end
for i=1:numel(paths)
 old=char(paths{i}); parts=strsplit(strrep(old,'\','/'),'/');
 if numel(parts)>=3&&strcmp(parts{end-2},'Studies')&&strcmp(parts{end},'outer_study.mat')
  assert(~ismember(string(parts{end-1}),["." ".." ""]),'Invalid study subfolder');
  local=fullfile(base,'Studies',parts{end-1},parts{end});
  if isfolder(fullfile(base,'Studies'))||isfile(fullfile(base,'study_manifest.mat'))
   assert(isfile(local),'Missing local study: %s. Restore the complete Studies folder.',local);
   paths{i}=local; continue
  end
 end
 assert(isfile(old),'Missing study: %s',old);
end
end