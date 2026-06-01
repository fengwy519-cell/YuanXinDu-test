function test_solve_standalone(output_dir_base)
% test_solve_standalone — 守护 solve/ 的"独立可打包"架构约束
%
% 守护什么: solve/ 下任何 .m 都**不引用**只在 simulate/ 或 reliability/ 中定义的函数,
%   因此 solve/ 可整体拷出独立使用 (addpath(genpath('solve')) 即得完整解算工具)。
% 为何重要: 这是项目对外交付的核心承诺; 未来若有人在 solve/ 里误调 simulate/reliability
%   的函数, 本测试立即失败, 防止"解算核心悄悄长出外部依赖"。
% 做法: 纯静态扫描 (genpath + 文件读 + regexp), 秒级, Octave/MATLAB 通用。

if nargin < 1, output_dir_base = 'output/test_artifacts'; end %#ok<NASGU>
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = fileparts(fileparts(pwd));
else, proj_root = fileparts(fileparts(fileparts(this_file))); end

solve_dir = fullfile(proj_root, 'solve');
assert(exist(solve_dir, 'dir') == 7, 'solve/ 目录不存在');

solve_files = list_m(solve_dir);
assert(~isempty(solve_files), 'solve/ 下未发现 .m 文件');
solve_names = base_set(solve_files);

% 只在 simulate/ 或 reliability/ 中定义、solve/ 中没有同名的函数 = "外部符号"
ext_names = unique([ base_set(list_m(fullfile(proj_root, 'simulate'))), ...
                     base_set(list_m(fullfile(proj_root, 'reliability'))) ]);
ext_names = setdiff(ext_names, solve_names);

leaks = {};
for i = 1:numel(solve_files)
    txt  = regexprep(fileread(solve_files{i}), '%[^\n]*', '');   % 去行注释
    toks = unique(regexp(txt, '[A-Za-z]\w*', 'match'));
    hit  = intersect(toks, ext_names);
    if ~isempty(hit)
        leaks{end + 1} = sprintf('  %s -> {%s}', ...
            strrep(solve_files{i}, [proj_root filesep], ''), strjoin(hit, ', ')); %#ok<AGROW>
    end
end
assert(isempty(leaks), sprintf(['solve/ 泄漏依赖到 simulate/ 或 reliability/ ' ...
    '(破坏可打包性):\n%s'], strjoin(leaks, '\n')));

fprintf('[PASS] test_solve_standalone: solve/ 自洽 (%d 文件, 0 个外部依赖泄漏)\n', numel(solve_files));
end


% ================= helpers =================
function L = list_m(d)
L = {};
if exist(d, 'dir') ~= 7, return; end
dirs = strsplit(genpath(d), pathsep);          % 递归子目录 (Octave/MATLAB 通用)
for k = 1:numel(dirs)
    if isempty(dirs{k}), continue; end
    S = dir(fullfile(dirs{k}, '*.m'));
    for i = 1:numel(S)
        L{end + 1} = fullfile(dirs{k}, S(i).name); %#ok<AGROW>
    end
end
end

function names = base_set(files)
names = {};
for i = 1:numel(files)
    [~, n] = fileparts(files{i});
    names{end + 1} = n; %#ok<AGROW>
end
names = unique(names);
end
