function c=strip_retired_circle_options(c)
% Remove obsolete settings from historical saved configurations.
n=intersect({'partial_circle_enable','partial_min_arc_deg','partial_max_condition','partial_border_guard_px'},fieldnames(c));
if ~isempty(n), c=rmfield(c,n); end
if isfield(c,'center_quality')
 n=intersect({'partial_validation_limit_px','partial_validation_min_success','validate_partial'},fieldnames(c.center_quality));
 if ~isempty(n), c.center_quality=rmfield(c.center_quality,n); end
end
end
