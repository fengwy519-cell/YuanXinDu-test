function s=measurement_status_cn(status)
switch char(status)
 case 'confirmed_candidate', s='匹配已确认';
 case 'review', s='待复核';
 case 'check_edges', s='接缝待检查';
 case 'disconnected', s='视场未连通';
 otherwise, s=char(status);
end
end
