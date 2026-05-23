function [all_stats, all_runs, output_dir] = run_uncertainty_test(test_cfg_override)
% run_uncertainty_test  一键跑完仿真不确定度测试: 仿真 → 拟合 → 统计 → 出图.
%
% v0.1.1+ 多 pattern 支持: 对 test_cfg.pattern_list 中每个 pattern 独立跑完整
% (z × N) 二维扫描, 输出按 pattern 子目录组织, 顶层产 multi_pattern 汇总
% (CSV + Markdown + 对比图).
%
% 用法:
%   [all_stats, all_runs, output_dir] = run_uncertainty_test();           % 默认单 A2 (v0.1.1 兼容)
%   [...] = run_uncertainty_test(struct('pattern_list', ...                % 9 patterns 全跑
%               {{'A1','A2','A3','A4','B1','B2','B3','B4','B5'}}))
%   [...] = run_uncertainty_test(struct('pattern_list', {{'A2','B3'}}, ...
%                                       'N_frames_list', [10, 30]))
%
% 输入:
%   test_cfg_override  (可选) struct, 覆盖 config_test 中的字段
%
% 输出:
%   all_stats   struct, 每 pattern 一个字段, 值 = 该 pattern 的 stats_table
%   all_runs    struct, 每 pattern 一个字段, 值 = 该 pattern 的 all_frame_sets
%   output_dir  char, 本次运行的输出目录 (含时间戳)
%
% 目录结构:
%   results/<ts>/
%     <pattern>/                            # 每 pattern 独立产物 (与 v0.1.1 兼容)
%       raw_results.mat / stats_table.csv / report.md / figures/...
%     multi_pattern_summary.csv             # 顶层 (z, N, pattern) 三维表
%     multi_pattern_summary.md              # 多 pattern 对比 (s_u / N_required)
%     figures/
%       compare_sigma_repeat.png
%       compare_n_required.png

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end

    addpath(fullfile(proj_root, 'cfg'));
    addpath(genpath(fullfile(proj_root, 'src')));
    addpath(genpath(fileparts(this_file)));

    %% --- 配置 ---
    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg);
    assert(ok, sprintf('cfg invalid: %s', msg));

    test_cfg = config_test();

    if nargin >= 1 && ~isempty(test_cfg_override) && isstruct(test_cfg_override)
        fn = fieldnames(test_cfg_override);
        for k = 1:numel(fn)
            test_cfg.(fn{k}) = test_cfg_override.(fn{k});
        end
        test_cfg.N_max = max(test_cfg.N_frames_list);
    end

    if ~isfield(test_cfg, 'pattern_list') || isempty(test_cfg.pattern_list)
        test_cfg.pattern_list = {'A2'};
    end
    pattern_list = test_cfg.pattern_list;
    n_patterns = numel(pattern_list);

    if isempty(test_cfg.field_uv_map)
        test_cfg.field_uv_map = get_default_field_grid(cfg, pattern_list);
    end

    %% --- 输出目录 ---
    ts = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
    output_dir = fullfile(proj_root, test_cfg.output_dir_base, ts);
    if ~exist(output_dir, 'dir')
        [success_flag, mkdir_msg, ~] = mkdir(output_dir);
        assert(success_flag, sprintf('cannot mkdir %s: %s', output_dir, mkdir_msg));
    end
    fprintf('[run_uncertainty_test] output dir: %s\n', output_dir);
    fprintf('Pattern list (%d): %s\n', n_patterns, strjoin(pattern_list, ', '));

    %% --- 外循环 pattern ---
    all_stats = struct();
    all_runs  = struct();
    t_total_start = tic;

    for ip = 1:n_patterns
        pname = pattern_list{ip};
        fprintf('\n=== [%d/%d] pattern = %s ===\n', ip, n_patterns, pname);

        feature_spec = build_feature_spec(pname, cfg);

        % 窗口大小: 优先 test_cfg.window_pix_map.(pname), 否则自适应
        if ~isempty(test_cfg.window_pix_map) ...
                && isfield(test_cfg.window_pix_map, pname)
            W = test_cfg.window_pix_map.(pname);
        else
            W = compute_feature_window_pix(feature_spec, cfg);
        end
        fprintf('  feature_spec: %s, window = %d pix\n', pname, W);

        % 把 W 注入 sub_cfg (不污染主 test_cfg)
        sub_cfg = test_cfg;
        sub_cfg.window_pix_for_this_pattern = W;

        % 每 pattern 一个子目录
        pat_dir = fullfile(output_dir, pname);
        if ~exist(pat_dir, 'dir'), mkdir(pat_dir); end

        % 主循环: 对每个 z 仿真 N_max 帧
        n_z = numel(sub_cfg.z_list_mm);
        frame_sets = cell(n_z, 1);
        t_p_start = tic;

        for iz = 1:n_z
            z = sub_cfg.z_list_mm(iz);
            t_z_start = tic;
            fprintf('  [z %d/%d] %+.2f mm × %d frames ... ', ...
                iz, n_z, z, sub_cfg.N_max);
            frame_sets{iz} = simulate_frame_set(z, iz, sub_cfg, cfg, feature_spec);
            fprintf('done (%.1fs, qc=%.0f%%)\n', toc(t_z_start), ...
                100 * mean(frame_sets{iz}.qc_pass_arr));
        end

        stats_table = compute_statistics(frame_sets, sub_cfg);

        % 添加 pattern 列
        if ~ismember('pattern', stats_table.Properties.VariableNames)
            stats_table.pattern = repmat({pname}, height(stats_table), 1);
            % 把 pattern 放到第一列, 提升可读性
            cols = stats_table.Properties.VariableNames;
            new_order = [cols(end), cols(1:end-1)];
            stats_table = stats_table(:, new_order);
        end

        % 保存到 pattern 子目录
        save_results(pat_dir, frame_sets, stats_table, sub_cfg, cfg, toc(t_p_start));

        fig_dir = fullfile(pat_dir, 'figures');
        if ~exist(fig_dir, 'dir'), mkdir(fig_dir); end
        plot_all_for_pattern(stats_table, frame_sets, sub_cfg, fig_dir);

        if sub_cfg.export_md_table
            export_markdown_table(stats_table, pat_dir);
        end

        if sub_cfg.generate_report
            generate_report(stats_table, frame_sets, sub_cfg, pat_dir);
        end

        all_stats.(pname) = stats_table;
        all_runs.(pname)  = frame_sets;

        fprintf('  pattern %s elapsed: %.1f s\n', pname, toc(t_p_start));
    end

    t_total = toc(t_total_start);
    fprintf('\nTotal elapsed: %.1f s (%d patterns)\n', t_total, n_patterns);

    %% --- 顶层多 pattern 汇总 ---
    if n_patterns > 1
        fprintf('Writing multi-pattern summary ...\n');
        write_multi_pattern_summary(all_stats, test_cfg, output_dir);
        plot_multi_pattern_comparison(all_stats, test_cfg, output_dir);
    end

    fprintf('[run_uncertainty_test] complete. All artifacts in %s\n', output_dir);
end


% ============================================================
function plot_all_for_pattern(stats_table, frame_sets, sub_cfg, fig_dir)
    if sub_cfg.plot_error_bar
        plot_error_bar_vs_z(stats_table, fig_dir, sub_cfg.show_figs);
    end
    if sub_cfg.plot_sigma_compare
        plot_sigma_comparison(stats_table, fig_dir, sub_cfg.show_figs);
    end
    if sub_cfg.plot_heatmap
        plot_heatmaps(stats_table, fig_dir, sub_cfg.show_figs);
    end
    if sub_cfg.plot_boxplot
        plot_boxplot(frame_sets, sub_cfg, fig_dir, sub_cfg.show_figs);
    end
    if sub_cfg.plot_scatter_cloud
        plot_scatter_cloud(frame_sets, sub_cfg, fig_dir, sub_cfg.show_figs);
    end
    if sub_cfg.plot_convergence
        plot_convergence(stats_table, fig_dir, sub_cfg.show_figs);
    end
    if sub_cfg.plot_n_required
        plot_n_required(stats_table, sub_cfg, fig_dir, sub_cfg.show_figs);
    end
end


function write_multi_pattern_summary(all_stats, test_cfg, output_dir)
% 把每 pattern 的 stats_table 拼成一个长表, 写 CSV + Markdown 简表
    pattern_list = fieldnames(all_stats);
    big_table = [];
    for k = 1:numel(pattern_list)
        t = all_stats.(pattern_list{k});
        if isempty(big_table)
            big_table = t;
        else
            big_table = [big_table; t]; %#ok<AGROW>
        end
    end
    writetable(big_table, fullfile(output_dir, 'multi_pattern_summary.csv'));

    % Markdown: 取 N_frames = max 的行, 列出每 (pattern, z) 的 σ_repeat / N_required
    N_target = max(test_cfg.N_frames_list);
    md_path = fullfile(output_dir, 'multi_pattern_summary.md');
    fid = fopen(md_path, 'w');
    if fid > 0
        fprintf(fid, '# Multi-pattern Uncertainty Test Summary\n\n');
        fprintf(fid, '**Criterion**: σ_mean ≤ %.4f pix\n\n', test_cfg.criterion_sigma_mean_pix);
        fprintf(fid, 'σ_repeat(z, pattern) at N_frames = %d:\n\n', N_target);

        % 透视成 z × pattern
        z_list = unique(big_table.z_mm);
        fprintf(fid, '| z (mm) |');
        for k = 1:numel(pattern_list), fprintf(fid, ' %s |', pattern_list{k}); end
        fprintf(fid, '\n|---|');
        for k = 1:numel(pattern_list), fprintf(fid, '---|'); end
        fprintf(fid, '\n');

        for iz = 1:numel(z_list)
            z = z_list(iz);
            fprintf(fid, '| %+.1f |', z);
            for k = 1:numel(pattern_list)
                t = all_stats.(pattern_list{k});
                row = t(abs(t.z_mm - z) < 1e-9 & t.N_frames == N_target, :);
                if isempty(row)
                    fprintf(fid, ' — |');
                else
                    su = max(row.sigma_repeat_u_pix, row.sigma_repeat_v_pix);
                    fprintf(fid, ' %.4f |', su);
                end
            end
            fprintf(fid, '\n');
        end

        fprintf(fid, '\n## N_required(z) by pattern (frames needed to reach criterion)\n\n');
        fprintf(fid, '| z (mm) |');
        for k = 1:numel(pattern_list), fprintf(fid, ' %s |', pattern_list{k}); end
        fprintf(fid, '\n|---|');
        for k = 1:numel(pattern_list), fprintf(fid, '---|'); end
        fprintf(fid, '\n');

        for iz = 1:numel(z_list)
            z = z_list(iz);
            fprintf(fid, '| %+.1f |', z);
            for k = 1:numel(pattern_list)
                t = all_stats.(pattern_list{k});
                row = t(abs(t.z_mm - z) < 1e-9 & t.N_frames == N_target, :);
                if isempty(row)
                    fprintf(fid, ' — |');
                else
                    su = max(row.sigma_repeat_u_pix, row.sigma_repeat_v_pix);
                    N_req = ceil((su / test_cfg.criterion_sigma_mean_pix)^2);
                    fprintf(fid, ' %d |', N_req);
                end
            end
            fprintf(fid, '\n');
        end

        fclose(fid);
    end
end


function plot_multi_pattern_comparison(all_stats, test_cfg, output_dir)
    fig_dir = fullfile(output_dir, 'figures');
    if ~exist(fig_dir, 'dir'), mkdir(fig_dir); end

    pattern_list = fieldnames(all_stats);
    N_target = max(test_cfg.N_frames_list);

    % --- σ_repeat vs z, 每 pattern 一条 ---
    fig = figure('Visible', 'off', 'Position', [100, 100, 900, 480]);
    hold on;
    z_all = test_cfg.z_list_mm;
    for k = 1:numel(pattern_list)
        t = all_stats.(pattern_list{k});
        rows = t(t.N_frames == N_target, :);
        rows = sortrows(rows, 'z_mm');
        su = max(rows.sigma_repeat_u_pix, rows.sigma_repeat_v_pix);
        semilogy(rows.z_mm, max(su, 1e-5), 'o-', 'LineWidth', 1.2, ...
                 'DisplayName', pattern_list{k});
    end
    yline(test_cfg.criterion_sigma_mean_pix, 'r--', 'LineWidth', 1.4, ...
          'Label', sprintf('criterion = %.3g', test_cfg.criterion_sigma_mean_pix));
    xlabel('z (mm)');
    ylabel('\sigma_{repeat} (pix, log)');
    title(sprintf('Per-pattern σ_{repeat}(z) at N = %d frames', N_target));
    legend('Location', 'best');
    grid on;
    saveas(fig, fullfile(fig_dir, 'compare_sigma_repeat.png'));
    close(fig);

    % --- N_required vs z, 每 pattern 一条 ---
    fig = figure('Visible', 'off', 'Position', [100, 100, 900, 480]);
    hold on;
    for k = 1:numel(pattern_list)
        t = all_stats.(pattern_list{k});
        rows = t(t.N_frames == N_target, :);
        rows = sortrows(rows, 'z_mm');
        su = max(rows.sigma_repeat_u_pix, rows.sigma_repeat_v_pix);
        N_req = ceil((su / test_cfg.criterion_sigma_mean_pix).^2);
        semilogy(rows.z_mm, max(N_req, 1), 'o-', 'LineWidth', 1.2, ...
                 'DisplayName', pattern_list{k});
    end
    xlabel('z (mm)');
    ylabel('N_{required} (frames, log)');
    title(sprintf('Per-pattern N_{required}(z) for σ_{mean} ≤ %.3g pix', ...
                  test_cfg.criterion_sigma_mean_pix));
    legend('Location', 'best');
    grid on;
    saveas(fig, fullfile(fig_dir, 'compare_n_required.png'));
    close(fig);
end
