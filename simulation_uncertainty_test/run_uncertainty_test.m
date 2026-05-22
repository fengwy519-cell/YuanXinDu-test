function [stats_table, all_frame_sets, output_dir] = run_uncertainty_test(test_cfg_override)
% run_uncertainty_test  一键跑完仿真不确定度测试: 仿真 → 拟合 → 统计 → 出图.
%
%   [stats_table, all_frame_sets, output_dir] = run_uncertainty_test()
%   [...] = run_uncertainty_test(test_cfg_override)
%
% 输入:
%   test_cfg_override  (可选) struct, 覆盖 config_test 中的字段
%                      用法: 传 struct('N_frames_list', [10, 30]) 仅覆盖该字段
%                      不传则全用 config_test() 默认值
%
% 输出:
%   stats_table     table, 见 compute_statistics
%   all_frame_sets  cell array, 每个元素是 simulate_frame_set 的 frame_set
%   output_dir      char, 本次运行的输出目录 (含时间戳)
%
% 流程:
%   (1) 加载 cfg + test_cfg, 应用 override, 校验
%   (2) 建输出目录 results/<YYYYMMDD_HHMMSS>/
%   (3) 对每个 z, 调 simulate_frame_set 仿真+拟合 N_max 帧
%   (4) compute_statistics 聚合成 stats_table
%   (5) save_results 写 MAT/CSV/log
%   (6) 按 test_cfg 开关绘图
%
% 设计准则:
%   - 完全独立运行, 不修改任何原有代码 (只 addpath)
%   - 所有参数集中在 config_test.m, 不在本文件内出现魔法数
%   - 进度条 (fprintf) 显示当前 (z, frame) 状态

    %% --- 1. 解析项目根目录, 添加路径 ---
    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));  % .../test/simulation_uncertainty_test/run_uncertainty_test.m → .../test
    end

    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));
    addpath(genpath(fileparts(this_file)));   % 本模块自身的 core/ 和 viz/

    %% --- 2. 配置 ---
    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg);
    assert(ok, sprintf('cfg invalid: %s', msg));

    test_cfg = config_test();

    % override: 用户传入的字段覆盖默认
    if nargin >= 1 && ~isempty(test_cfg_override) && isstruct(test_cfg_override)
        fn = fieldnames(test_cfg_override);
        for k = 1:numel(fn)
            test_cfg.(fn{k}) = test_cfg_override.(fn{k});
        end
        % override 后 N_max 重算
        test_cfg.N_max = max(test_cfg.N_frames_list);
    end

    %% --- 3. 输出目录 (带时间戳) ---
    ts = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
    output_dir = fullfile(proj_root, test_cfg.output_dir_base, ts);
    if ~exist(output_dir, 'dir')
        [success_flag, mkdir_msg, ~] = mkdir(output_dir);
        assert(success_flag, sprintf('cannot mkdir %s: %s', output_dir, mkdir_msg));
    end
    fprintf('[run_uncertainty_test] output dir: %s\n', output_dir);

    %% --- 4. 主循环: 对每个 z 仿真 N_max 帧 ---
    n_z = numel(test_cfg.z_list_mm);
    all_frame_sets = cell(n_z, 1);

    t_total_start = tic;
    fprintf('Total: %d z × %d frames = %d sim+fit calls. enable_tier2=%d\n', ...
        n_z, test_cfg.N_max, n_z * test_cfg.N_max, test_cfg.enable_tier2);

    for iz = 1:n_z
        z = test_cfg.z_list_mm(iz);
        t_z_start = tic;
        fprintf('  [%d/%d] z = %+.2f mm: simulating %d frames ... ', ...
            iz, n_z, z, test_cfg.N_max);
        all_frame_sets{iz} = simulate_frame_set(z, iz, test_cfg, cfg);
        fprintf('done (%.1f s, qc_pass=%.0f%%)\n', toc(t_z_start), ...
            100 * mean(all_frame_sets{iz}.qc_pass_arr));
    end
    t_elapsed_s = toc(t_total_start);
    fprintf('Total elapsed: %.1f s\n', t_elapsed_s);

    %% --- 5. 统计 ---
    fprintf('Computing statistics ... ');
    stats_table = compute_statistics(all_frame_sets, test_cfg);
    fprintf('done (%d rows)\n', height(stats_table));

    %% --- 6. 保存 ---
    fprintf('Saving artifacts:\n');
    save_results(output_dir, all_frame_sets, stats_table, test_cfg, cfg, t_elapsed_s);

    %% --- 7. 绘图 ---
    fig_dir = fullfile(output_dir, 'figures');
    if ~exist(fig_dir, 'dir'), mkdir(fig_dir); end
    fprintf('Plotting:\n');

    if test_cfg.plot_error_bar
        plot_error_bar_vs_z(stats_table, fig_dir, test_cfg.show_figs);
    end
    if test_cfg.plot_sigma_compare
        plot_sigma_comparison(stats_table, fig_dir, test_cfg.show_figs);
    end
    if test_cfg.plot_heatmap
        plot_heatmaps(stats_table, fig_dir, test_cfg.show_figs);
    end
    if test_cfg.plot_boxplot
        plot_boxplot(all_frame_sets, test_cfg, fig_dir, test_cfg.show_figs);
    end
    if test_cfg.plot_scatter_cloud
        plot_scatter_cloud(all_frame_sets, test_cfg, fig_dir, test_cfg.show_figs);
    end
    if test_cfg.plot_convergence
        plot_convergence(stats_table, fig_dir, test_cfg.show_figs);
    end
    if test_cfg.plot_n_required
        plot_n_required(stats_table, test_cfg, fig_dir, test_cfg.show_figs);
    end
    if test_cfg.export_md_table
        export_markdown_table(stats_table, output_dir);
    end

    %% --- 8. 综合判定报告 (5.1.5 准入 + V0-V3 + N_required) ---
    if test_cfg.generate_report
        fprintf('Generating compliance report:\n');
        generate_report(stats_table, all_frame_sets, test_cfg, output_dir);
    end

    fprintf('[run_uncertainty_test] complete. All artifacts in %s\n', output_dir);
end
