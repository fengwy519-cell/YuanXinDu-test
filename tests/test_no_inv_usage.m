function test_no_inv_usage()
% test_no_inv_usage  静态检查: 项目内所有 .m 文件禁止使用 MATLAB inv() 函数
%
% v0.1.1 硬性规则: docs/archive/CONTEXT.md §8.6
%   "禁用 inv(); 用 QR / 左除 (\)"
%
% 扫描范围: solve/, simulate/, reliability/, demos/, tests/
% 检测方法:
%   1) fileread 每个 .m
%   2) 按行扫描
%   3) 去掉行注释 (% 之后)
%   4) 去掉字符串字面量 ('...')
%   5) regexp '\binv\s*\(' (词边界 + 可空白 + 左括号)
%
% 任何命中即 error.
%
% 注意: 我们故意不豁免本测试文件 - 即使是写在注释中的 inv( 也会因为
% 注释剥离而消失, 但如果出现在代码或字符串中 (非注释、非字符串引用),
% 仍可能命中. 这里我们对测试文件中"inv("作为单词出现 in identifier
% 进行轻量豁免: 我们检查 *non-test* 路径下 (cfg, src, demos) 必须无命中,
% 同时 tests/ 下也扫一遍但允许我们在本文件中说明性提及 (经字符串/注释剥离后
% 不应产生命中).

% 准备路径
this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(pwd);
else
    proj_root = fileparts(fileparts(this_file));
end

% 扫描的根目录
scan_dirs = { ...
    fullfile(proj_root, 'solve'), ...
    fullfile(proj_root, 'simulate'), ...
    fullfile(proj_root, 'reliability'), ...
    fullfile(proj_root, 'demos'), ...
    fullfile(proj_root, 'tests') ...
};

% 列出所有 .m
all_files = {};
for k = 1:numel(scan_dirs)
    if exist(scan_dirs{k}, 'dir') ~= 7
        continue;
    end
    listing = dir(fullfile(scan_dirs{k}, '**', '*.m'));
    for j = 1:numel(listing)
        all_files{end+1} = fullfile(listing(j).folder, listing(j).name); %#ok<AGROW>
    end
end

assert(~isempty(all_files), ...
    'test_no_inv_usage: no .m files found - check project layout');

% 逐文件、逐行扫描
violations = {};
for fi = 1:numel(all_files)
    fpath = all_files{fi};

    % 本文件自身豁免: 我们引用 inv() 字符串做检查, 不算违规
    if strcmp(fpath, this_file)
        continue;
    end

    txt = fileread(fpath);
    lines = regexp(txt, '\r?\n', 'split');

    for li = 1:numel(lines)
        L = lines{li};

        % 1) 去掉行注释 (% 之后)
        pct_pos = strfind(L, '%');
        if ~isempty(pct_pos)
            L_code = L(1:pct_pos(1)-1);
        else
            L_code = L;
        end

        % 2) 去掉单引号字符串内容 (粗略匹配 '...')
        L_clean = regexprep(L_code, '''[^'']*''', '');

        % 3) 去掉双引号字符串内容 ("...")
        L_clean = regexprep(L_clean, '"[^"]*"', '');

        % 4) 匹配 inv( 作为函数调用 (词边界, 可有空白)
        if ~isempty(regexp(L_clean, '\binv\s*\(', 'once'))
            % 给出相对路径以便定位
            rel_path = strrep(fpath, proj_root, '<proj>');
            violations{end+1} = sprintf( ...
                '%s : line %d : %s', rel_path, li, strtrim(L)); %#ok<AGROW>
        end
    end
end

% 报告
n_files = numel(all_files);
if isempty(violations)
    fprintf('test_no_inv_usage: PASSED - scanned %d .m files, no inv() usage detected\n', ...
        n_files);
else
    msg = sprintf( ...
        ['test_no_inv_usage: FAILED - found %d inv() usage(s) (v0.1.1 hard rule):\n  %s\n', ...
         'Replace with QR decomposition or backslash (\\) operator.'], ...
        numel(violations), strjoin(violations, sprintf('\n  ')));
    error('test_no_inv_usage:violation', '%s', msg);
end
end
