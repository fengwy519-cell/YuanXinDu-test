function results = run_all_tests(verbose)
% run_all_tests  跑 tests/ 下**全部** test_*.m (含 tests/_legacy/), 自动发现, 不维护清单。
%
% 用法:  run_all_tests()  /  results = run_all_tests();
% 核心子集 (秒级~分钟级) 见 code_test()。每个测试守护什么见 tests/README.md。
%
% 自动发现 = 新增/移动测试无需改本文件; 永不与实际测试文件脱节。

if nargin < 1, verbose = true; end
this_file = mfilename('fullpath');
if isempty(this_file), proj_root = fileparts(pwd);
else, proj_root = fileparts(fileparts(this_file)); end

addpath(genpath(fullfile(proj_root, 'solve')));
addpath(genpath(fullfile(proj_root, 'simulate')));
addpath(genpath(fullfile(proj_root, 'reliability')));
addpath(genpath(fullfile(proj_root, 'tests')));
addpath(fullfile(proj_root, 'demos'));
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try, pkg load image;  catch, end
    try, pkg load signal; catch, end
    addpath(fullfile(proj_root, 'simulate', 'octave_compat'), '-begin');
    try, graphics_toolkit('gnuplot'); catch, end
end

% 自动发现 tests/ 下所有 test_*.m (递归, 含 _legacy/)
dirs = strsplit(genpath(fullfile(proj_root, 'tests')), pathsep);
test_names = {};
for k = 1:numel(dirs)
    if isempty(dirs{k}), continue; end
    S = dir(fullfile(dirs{k}, 'test_*.m'));
    for i = 1:numel(S)
        [~, nm] = fileparts(S(i).name);
        test_names{end + 1} = nm; %#ok<AGROW>
    end
end
test_names = unique(test_names);

results = run_named_tests(test_names, verbose, 'run_all_tests — 全量 (含 _legacy)');

if sum(~[results.passed]) > 0 && nargout == 0
    error('run_all_tests:failures', '%d test(s) failed', sum(~[results.passed]));
end
end
