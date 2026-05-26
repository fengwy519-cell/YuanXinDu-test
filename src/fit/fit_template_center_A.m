function result = fit_template_center_A(image_patch, feature_spec, ...
                                         u_init_pix, v_init_pix, z_mm, cfg, opts)
% fit_template_center_A  (Task 3) A 类 (concentric) 模板中心拟合 — 薄壳
%
% 用法等同 fit_template_center; 但断言 feature_spec.type == 'concentric'.
% Pattern-aware 默认 (window_radius / search_radius / circular mask) 在
% fit_template_center 内部按 type 设置, 这里只做类型校验 + 显式调用.
%
% 这层壳的存在意义:
%   1. 上层 (run_pattern_telecentricity, Task 3 后续 shadow 接入) 可以
%      按 pattern 类显式选择入口, 不必把 type detection 散布到调用点.
%   2. 未来若 A 类需要不同的 init / 收敛策略 (例如 multi-start), 可以在
%      这里独立扩展, 不影响 B 类路径.
%
% 输入 / 输出 同 fit_template_center, 详见该文件文档.

if nargin < 7 || isempty(opts), opts = struct(); end

assert(isstruct(feature_spec) && isfield(feature_spec, 'type'), ...
    'fit_template_center_A: feature_spec must have .type');
assert(strcmpi(char(feature_spec.type), 'concentric'), ...
    'fit_template_center_A: expected type=concentric, got %s', ...
    char(feature_spec.type));

result = fit_template_center(image_patch, feature_spec, ...
    u_init_pix, v_init_pix, z_mm, cfg, opts);

end
