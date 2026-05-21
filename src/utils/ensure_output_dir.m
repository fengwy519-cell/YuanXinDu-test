function output_dir = ensure_output_dir(base, sub)
% ensure_output_dir  确保输出子目录存在, 不存在则创建, 返回完整路径.
%
%   output_dir = ensure_output_dir(base, sub)
%
% 输入:
%   base : char/string   输出根目录 (例如 'output' 或 'output/test_artifacts')
%   sub  : char/string   子目录名 (例如 'fit_A2_center_V0')
%
% 输出:
%   output_dir : char    fullfile(base, sub) 的字符串路径
%
% 说明:
%   - 满足背景文档第 11 章硬性规则第 10 条:
%     "所有 demo 和 test 函数, 函数开头必须显式 mkdir 子目录".
%   - 若 base 或 sub 中含路径分隔符或多级, 也能正确处理.
%   - 已存在的目录不会报错 (mkdir 内部已处理).
%
% 单元测试覆盖: 见 tests/test_extract_radial_edges.m 等使用处.
%
% v0.1.1, 2026-05-19.

    arguments
        base  (1, :) char
        sub   (1, :) char
    end

    output_dir = fullfile(base, sub);

    if ~exist(output_dir, 'dir')
        % mkdir 自动创建多级父目录, 已存在不报错 (会有 warning, 用 [~, ~] 抑制)
        [success_flag, msg_str, ~] = mkdir(output_dir);
        if ~success_flag
            error('ensure_output_dir:mkdir_fail', ...
                  'Failed to create output dir %s: %s', output_dir, msg_str);
        end
    end
end
