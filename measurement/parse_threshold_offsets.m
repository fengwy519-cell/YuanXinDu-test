function vals=parse_threshold_offsets(txt)
% Parse explicit integer DN offsets or start:step:end without eval.
% Always include zero; require a symmetric triplet for default ranking.
txt=strtrim(char(txt));
if isempty(txt), error('Enter threshold offsets.'); end
if any(txt==':')
 tok=regexp(txt,'^([+-]?[0-9]+)\s*:\s*([+-]?[0-9]+)\s*:\s*([+-]?[0-9]+)$','tokens','once');
 if isempty(tok), error('Use start:step:end or an explicit integer DN vector.'); end
 v=str2double(tok);
 if any(~isfinite(v))||v(2)==0||abs(v(1))>65535||abs(v(3))>65535
  error('Invalid scan range or step.');
 end
 n=(v(3)-v(1))/v(2);
 if n<0||n>1000, error('Invalid scan direction or more than 1001 values.'); end
 vals=v(1):v(2):v(3);
else
 if txt(1)=='['
  if txt(end)~=']', error('Unmatched brackets.'); end
  txt=strtrim(txt(2:end-1));
 end
 txt=regexprep(txt,'[,;]',' ');
 parts=regexp(strtrim(txt),'\s+','split');
 if isempty(parts)||any(cellfun(@(s)isempty(regexp(s,'^[+-]?[0-9]+$','once')),parts))
  error('Use integer DN values separated by spaces or commas.');
 end
 vals=str2double(parts);
end
vals=unique([0 vals(:)']);
if numel(vals)<3||numel(vals)>1001||any(~isfinite(vals))||any(abs(vals)>65535)
 error('Use 3 to 1001 distinct offsets within +/-65535 DN.');
end
h=min(diff(vals)); has=false;
for k=1:numel(vals)
 if any(vals==vals(k)-h)&&any(vals==vals(k)+h), has=true; break; end
end
if ~has, error('Scan must include a symmetric triplet at the minimum step.'); end
end
