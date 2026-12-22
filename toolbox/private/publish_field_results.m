function dest=publish_field_results(project,r)
dest='';
if ~r.summary.ready, return; end
[~,tag]=fileparts(r.output);
parent=fullfile(project,'04_FinalResults');
if ~isfolder(parent), [ok,msg]=mkdir(parent); assert(ok,'%s',msg); end
dest=fullfile(parent,tag);
assert(~isfolder(dest)&&~isfile(dest),'Report already exists: %s',dest);
tmp=tempname(parent); [ok,msg]=mkdir(tmp); assert(ok,'%s',msg);
try
 book=fullfile(tmp,'01_测量结果汇总.xlsx');
 writetable(r.report.summary,book,'Sheet','测量结果');
 writetable(r.report.worst,book,'Sheet','最大角度差点对');
 writetable(r.report.points,book,'Sheet','各点倾角');
 writetable(r.selection,book,'Sheet','图案取舍');
 writetable(r.edges,book,'Sheet','重叠区域一致性');
 writetable(r.bias,book,'Sheet','视场偏置');
 if isfield(r.config,'pattern_review')
  writetable(r.config.pattern_review,book,'Sheet','人工复核记录');
  writetable(r.config.review_baseline,book,'Sheet','复核前结果');
 end
 if any(r.pairs.excluded)
  writetable(r.pairs(r.pairs.excluded,:),book,'Sheet','配对排除记录');
 end
 if r.config.plots
  files={'FieldResult.png','Match_Map.png','Overlap_Consistency.png','Angle_Comparison.png','FieldSelection.png'};
  labels={'02_全视场相对远心度.png','03_重合图案空间分布.png','04_重合区域倾角一致性.png','05_场间偏置补偿对比.png','06_主光线倾角与图案取舍.png'};
  for i=1:numel(files)
   [ok,msg]=copyfile(fullfile(r.output,files{i}),fullfile(tmp,labels{i})); assert(ok,'%s',msg);
  end
 end
 [ok,msg]=movefile(tmp,dest); assert(ok,'%s',msg);
catch err
 if isfolder(tmp), rmdir(tmp,'s'); end
 rethrow(err);
end
end
