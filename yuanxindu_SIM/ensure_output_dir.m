function output_dir = ensure_output_dir(output_dir_base, sub_dir_name)
% ensure_output_dir - 确保输出目录存在, 不存在则创建. 三方共用工具函数.
%
% 输入:
%   output_dir_base   char,  基目录 (如 'output'). 默认 'output'.
%   sub_dir_name      char,  子目录名 (如 'sim_demos'). 默认 '.'.
%
% 输出:
%   output_dir        char,  完整路径, 已创建并存在
%
% 示例:
%   out = ensure_output_dir('output', 'sim_demos');
%   imwrite(I, fullfile(out, 'z0.png'));
%
% 硬性规则 (PROJECT_BACKGROUND.md 第 11 章 #10):
%   所有 demo/test 函数必须用此工具显式创建子目录, 不依赖默认行为.

    if nargin < 1 || isempty(output_dir_base)
        output_dir_base = 'output';
    end
    if nargin < 2 || isempty(sub_dir_name)
        sub_dir_name = '.';
    end

    output_dir = fullfile(output_dir_base, sub_dir_name);

    if ~exist(output_dir, 'dir')
        mkdir(output_dir);
    end
end
