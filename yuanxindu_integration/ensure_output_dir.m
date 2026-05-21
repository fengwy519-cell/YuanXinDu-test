function out_dir = ensure_output_dir(base_dir, sub_dir)
% ensure_output_dir  确保输出目录存在, 不存在则创建
%
% 用法:
%   out_dir = ensure_output_dir('output', 'e2e_demo');
%   % 若不存在则 mkdir('output/e2e_demo')
%
% 输入:
%   base_dir   char, 顶层目录 (相对或绝对路径)
%   sub_dir    char (可选, 默认 ''), 子目录
%
% 输出:
%   out_dir    char, 完整目录路径 (规范化分隔符)
%
% 说明:
%   - 不依赖 MATLAB 默认行为, 显式调用 mkdir.
%   - 已存在时不报错 (mkdir 自身允许 existing dir).
%   - 用 fullfile 拼接路径, 跨平台兼容.

if nargin < 1 || isempty(base_dir)
    error('ensure_output_dir:bad_input', 'base_dir cannot be empty');
end
if ~ischar(base_dir)
    error('ensure_output_dir:bad_input', 'base_dir must be char');
end
if nargin < 2
    sub_dir = '';
end

if isempty(sub_dir)
    out_dir = base_dir;
else
    if ~ischar(sub_dir)
        error('ensure_output_dir:bad_input', 'sub_dir must be char');
    end
    out_dir = fullfile(base_dir, sub_dir);
end

% 显式 mkdir, 兼容已存在情况
if ~exist(out_dir, 'dir')
    [ok, msg] = mkdir(out_dir);
    if ~ok
        error('ensure_output_dir:mkdir_failed', ...
            'failed to create %s: %s', out_dir, msg);
    end
end

end
