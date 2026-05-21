function final = combine_object_image_verdict(summary_obj, summary_img, cfg)
% combine_object_image_verdict  合并 object-side / image-side 结果为最终判定
%
% 用法:
%   final = combine_object_image_verdict(summary_obj, [], cfg);
%   final = combine_object_image_verdict(summary_obj, summary_img, cfg);
%
% 输入:
%   summary_obj   struct, 来自 global_synth (object-side)
%   summary_img   struct 或 [], 来自 global_synth (image-side); v0.1 通常 []
%   cfg           来自 cfg_default
%
% 输出 final struct, 含:
%   summary_obj, summary_img
%   pass_obj   logical
%   pass_img   logical 或 NaN (img 为空时)
%   final_verdict_str ∈
%     {'PASS', 'PASS_OBJECT_ONLY', 'FAIL_OBJECT', 'FAIL_OR_DISPUTE'}
%   cfg_snapshot, timestamp
%
% v0.1 关键: **不使用三元表达式**, 全部用 if/else.

if nargin < 2
    summary_img = [];
end

final = struct();
final.summary_obj = summary_obj;
final.summary_img = summary_img;

% --- pass_obj ---
pass_obj = (summary_obj.theta_raw_max_mrad + summary_obj.U_raw_k2_mrad) <= ...
           cfg.theta_spec_mrad;
final.pass_obj = pass_obj;

% --- pass_img + verdict ---
if isempty(summary_img)
    final.pass_img = NaN;
    if pass_obj
        final.final_verdict_str = 'PASS_OBJECT_ONLY';
    else
        final.final_verdict_str = 'FAIL_OBJECT';
    end
else
    pass_img = (summary_img.theta_raw_max_mrad + summary_img.U_raw_k2_mrad) <= ...
               cfg.theta_spec_mrad;
    final.pass_img = pass_img;

    if pass_obj && pass_img
        final.final_verdict_str = 'PASS';
    else
        final.final_verdict_str = 'FAIL_OR_DISPUTE';
    end
end

final.cfg_snapshot = cfg;
final.timestamp    = datetime('now');

end
