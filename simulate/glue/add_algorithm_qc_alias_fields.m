function frame_result = add_algorithm_qc_alias_fields(frame_result)
% add_algorithm_qc_alias_fields  (Task 1) 给 frame_result 加 algorithm_qc_* alias
%
% 用法:
%   frame_result = add_algorithm_qc_alias_fields(frame_result);
%
% 输入:
%   frame_result   struct, 通常已含 .qc_pass / .qc_reason. 缺失则按默认值兜底.
%
% 输出 frame_result 新增字段:
%   .algorithm_qc_pass    = qc_pass                 (Task 1 legacy alias)
%   .algorithm_qc_reason  = qc_reason               (Task 1 legacy alias)
%   .algorithm_qc_stage   = 'legacy_alias'          (Task 5+ 升级:
%                              'centroid_uncertainty_qc' / 'coverage_qc' / ...)
%
% 设计要点:
%   Task 1 阶段不真正按 coverage / bias / sigma_model 判据计算 algorithm_qc;
%   只做 alias, 保证字段存在性, 字段语义在后续 Task 5/6 升级.
%   不修改任何原有 qc_pass / qc_reason 字段.

if ~isstruct(frame_result)
    error('add_algorithm_qc_alias_fields:invalid', ...
        'frame_result must be a struct');
end

if isfield(frame_result, 'qc_pass')
    frame_result.algorithm_qc_pass = logical(frame_result.qc_pass);
else
    frame_result.algorithm_qc_pass = false;
end

if isfield(frame_result, 'qc_reason')
    frame_result.algorithm_qc_reason = char(frame_result.qc_reason);
else
    frame_result.algorithm_qc_reason = 'unknown';
end

frame_result.algorithm_qc_stage = 'legacy_alias';

end
