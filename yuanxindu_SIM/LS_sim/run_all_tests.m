% run_all_tests.m
% 入口脚本: 添加路径并跑所有单元测试 + demo.
% MATLAB 与 Octave 兼容.

clear; clc;

% 添加路径
this_dir = fileparts(mfilename('fullpath'));
if isempty(this_dir), this_dir = pwd; end
addpath(this_dir);
addpath(fullfile(this_dir, 'src', 'utils'));
addpath(fullfile(this_dir, 'src', 'simulation'));
addpath(fullfile(this_dir, 'tests'));
addpath(fullfile(this_dir, 'demos'));

% Octave: 加载 image package + 本地 shim (MATLAB 不会执行此分支)
if exist('OCTAVE_VERSION', 'builtin') ~= 0
    try
        pkg load image;
    catch
        warning('image package not available; imgaussfilt may fail');
    end
    try
        pkg load signal;   % findpeaks
    catch
        warning('signal package not available; findpeaks may fail');
    end
    % Shim 必须在 pkg load 之后再 addpath, 才能优先覆盖 signal package 的 findpeaks
    addpath(fullfile(this_dir, 'octave_compat'), '-begin');
    % Octave 没有 'graphics-toolkit qt' 在无显示环境会报警, 设 gnuplot
    try
        graphics_toolkit('gnuplot');
    catch
    end
end

fprintf('\n=== test_compute_psf_sigma ===\n');
test_compute_psf_sigma('output/test_artifacts');

fprintf('\n=== test_simulate_A2_patch ===\n');
test_simulate_A2_patch('output/test_artifacts');

fprintf('\n=== demo_simulate_A2 ===\n');
demo_simulate_A2('output');

fprintf('\n=== ALL DONE ===\n');
