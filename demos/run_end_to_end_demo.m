function final = run_end_to_end_demo(output_dir_base, opts)
% run_end_to_end_demo  端到端 demo: 注入 θ_x=0.10 mrad, 跑完 pipeline, 验证反算
%
% 用法:
%   run_end_to_end_demo();                           % 默认 pattern_list = {'A2'}
%   run_end_to_end_demo('output');
%   run_end_to_end_demo('output', struct('pattern_list', {{'A1','A2','B3'}}));
%   run_end_to_end_demo('output', struct( ...
%       'pattern_list', {{'A1','A2','A3','A4','B1','B2','B3','B4','B5'}}, ...
%       'truth', struct('theta_x_obj_truth_mrad', 0.05, ...
%                       'theta_y_obj_truth_mrad', 0.00)));
%
% 输入:
%   output_dir_base   (可选, 默认 'output') char
%   opts              struct (可选), 字段:
%     .pattern_list    {1xN} cell, 要跑的 pattern, 默认 {'A2'} (维持 v0.1.1 行为)
%     .field_uv_map    struct, 每 pattern 对应的 sensor 视场点 (用作 metadata);
%                      默认调 get_default_field_grid(cfg, pattern_list) 用九宫格占位
%     .truth           struct, 共享真值; 默认 θ_x=0.10, θ_y=0, stage_apparent=0
%     .viz_level       'low'|'mid'|'high', 默认 'high' (每 z 都存仿真+overlay 图)
%     .N_z_min         per_feature_round 最少 z 点, 默认 3 (放宽以容忍小 pattern fail)
%     .verbose         logical, 默认 false
%     [透传到 run_pattern_telecentricity 的可选字段, 不在 opts 时取 cfg 默认]:
%     .N_frame         每 z 仿真帧数, 默认 cfg.N_frame=10
%     .N_round         重复轮数, 默认 cfg.N_round=1
%     .N_z             实际使用的 z 点数, 默认 numel(cfg.z_nominal_mm)
%     .seed_base       仿真种子基值, 默认 cfg.run_seed
%     .window_pix      ROI 大小, 默认按 pattern 自适应 (compute_feature_window_pix)
%
% 输出:
%   final             最终 verdict struct
%                       .pattern_list
%                       .results              {1xN} 每 pattern 的 run_pattern_telecentricity 输出
%                       .summary_csv_path
%                       .summary_md_path
%
% 兼容性: opts 缺省时默认 pattern_list = {'A2'}, 与 v0.1.1 历史行为等价
% (除 zone_id_str 改为 'F02_A2', 因走通用驱动). 单 A2 反算结果数值上与
% v0.1.1 一致.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = pwd;
    else
        proj_root = fileparts(fileparts(this_file));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1 || isempty(output_dir_base), output_dir_base = 'output'; end
    if nargin < 2, opts = struct(); end

    cfg = cfg_default();
    [ok, msg] = validate_cfg(cfg);
    assert(ok, sprintf('cfg invalid: %s', msg));
    cfg = validate_pipeline_config(cfg);  % Task 0: 二次校验 pipeline 模式开关

    if ~isfield(opts, 'pattern_list') || isempty(opts.pattern_list)
        opts.pattern_list = {'A2'};
    end
    if ~isfield(opts, 'field_uv_map') || isempty(opts.field_uv_map)
        opts.field_uv_map = get_default_field_grid(cfg, opts.pattern_list);
    end
    if ~isfield(opts, 'truth')
        opts.truth = struct( ...
            'theta_x_obj_truth_mrad', 0.10, ...
            'theta_y_obj_truth_mrad', 0.00, ...
            'stage_apparent_x_mrad',  0.00, ...
            'stage_apparent_y_mrad',  0.00);
    end
    if ~isfield(opts, 'verbose'),    opts.verbose    = false;  end
    if ~isfield(opts, 'viz_level'),  opts.viz_level  = 'high'; end
    if ~isfield(opts, 'N_z_min'),    opts.N_z_min    = 3;      end
    opts.truth.test_mode_str = 'object';

    output_dir = ensure_output_dir(output_dir_base, 'e2e_demo');

    pattern_list = opts.pattern_list;
    N = numel(pattern_list);

    fprintf('========== run_end_to_end_demo ==========\n');
    fprintf('Truth   theta_x = %.4f mrad, theta_y = %.4f mrad\n', ...
        opts.truth.theta_x_obj_truth_mrad, opts.truth.theta_y_obj_truth_mrad);
    fprintf('Pattern list (%d): %s\n', N, strjoin(pattern_list, ', '));

    results = cell(1, N);
    for k = 1:N
        pname = pattern_list{k};
        field_uv = opts.field_uv_map.(pname);

        fprintf('\n[%d/%d] %s @ field(u=%.0f, v=%.0f) ...\n', ...
            k, N, pname, field_uv.u_sensor_pix, field_uv.v_sensor_pix);

        % 每 pattern 子目录: 单独图 + simulation/ + overlay/ + summary
        pat_dir = ensure_output_dir(output_dir, sprintf('per_pattern_%s', pname));

        sub_opts = struct( ...
            'verbose',       opts.verbose, ...
            'full_pipeline', true, ...
            'viz_level',     opts.viz_level, ...
            'viz_dir',       pat_dir, ...
            'N_z_min',       opts.N_z_min);
        % 用户可在 opts 里传 N_frame / N_round / N_z / seed_base / window_pix,
        % 这里透传给 run_pattern_telecentricity (它们不在 sub_opts 默认里, 由驱动函数
        % 自己取 cfg 默认).
        for fwd = {'N_frame', 'N_round', 'N_z', 'seed_base', 'window_pix'}
            f = fwd{1};
            if isfield(opts, f) && ~isempty(opts.(f))
                sub_opts.(f) = opts.(f);
            end
        end

        res = run_pattern_telecentricity(pname, field_uv, opts.truth, cfg, sub_opts);

        results{k} = res;

        try
            % uz_vz + residuals: 需要 qc_pass 的 fres
            if res.qc_pass && ~isempty(res.all_fres)
                plot_uz_vz_fit(res.all_fres(1), fullfile(pat_dir, 'uz_vz.png'));
                plot_residuals(res.all_fres(1), fullfile(pat_dir, 'residuals.png'));
                if ~isempty(res.summary) && isfield(res.summary, 'uncertainty_budget') ...
                        && isfield(res.summary.uncertainty_budget, 'budget_table')
                    plot_uncertainty_budget(res.summary.uncertainty_budget, ...
                        fullfile(pat_dir, 'budget.png'));
                end
            end
            % sigma_centroid_vs_z: 即便 fres qc_fail 也要画 (zres 数据仍有)
            if isfield(res, 'all_zres_last_round') && ~isempty(res.all_zres_last_round)
                plot_sigma_centroid_vs_z(res.all_zres_last_round, pname, ...
                    fullfile(pat_dir, 'sigma_centroid_vs_z.png'));
            end
        catch err
            warning('plot failed for %s: %s', pname, err.message);
        end
        save(fullfile(pat_dir, 'res.mat'), 'res');

        if res.qc_pass
            % Task 1C: simulation 模式下展示语义改为 "algorithm QC" (verdict 字段
            % 值保留, 仅 console 标签不同). measurement 模式保留 "verdict".
            if strcmp(cfg.report_mode, 'simulation')
                verdict_label = 'algorithm_qc';
            else
                verdict_label = 'verdict';
            end
            fprintf('  → θ_x=%.4f, θ_y=%.4f mrad   %s=%s   (%.1fs)\n', ...
                res.theta_x_recovered_mrad, res.theta_y_recovered_mrad, ...
                verdict_label, res.verdict_str, res.elapsed_s);
        else
            fprintf('  → QC FAIL: %s   (%.1fs)\n', res.qc_reason, res.elapsed_s);
        end
    end

    % 顶层汇总
    plot_pattern_summary_table(results, opts.truth, output_dir);

    final = struct();
    final.pattern_list      = pattern_list;
    final.results           = results;
    final.truth             = opts.truth;
    final.summary_csv_path  = fullfile(output_dir, 'summary_table.csv');
    final.summary_md_path   = fullfile(output_dir, 'summary_table.md');
    final.summary_json_path = fullfile(output_dir, 'summary.json');
    final.output_dir        = output_dir;

    % 兼容历史: 单 pattern 时, 同步原 v0.1.1 字段 (final_verdict_str)
    if N == 1 && ~isempty(results{1}.summary)
        final.final_verdict_str = results{1}.summary.verdict_mode_str;
        final.summary           = results{1}.summary;
        final.all_fres          = results{1}.all_fres;
    end

    save(fullfile(output_dir, 'final.mat'), 'final');

    % Task 1C: 写 run-root summary.json (含所有 pattern 的 truth/fit/error)
    try
        write_summary_json(results, final.summary_json_path, cfg);
    catch err
        warning('run_end_to_end_demo:summary_json_write', ...
            'summary.json write failed: %s', err.message);
    end

    % Task 1D: 中文报告 (summary_ch.json + report_ch.md, 与 summary.json 同目录)
    final.summary_ch_json_path = fullfile(output_dir, 'summary_ch.json');
    final.report_ch_md_path    = fullfile(output_dir, 'report_ch.md');
    try
        write_chinese_report(results, output_dir, cfg);
    catch err
        warning('run_end_to_end_demo:chinese_report_write', ...
            'chinese report write failed: %s', err.message);
    end

    fprintf('\nAll patterns done. Outputs in %s\n', output_dir);
    fprintf('  summary.csv     : %s\n', final.summary_csv_path);
    fprintf('  summary.md      : %s\n', final.summary_md_path);
    fprintf('  summary.json    : %s\n', final.summary_json_path);
    fprintf('  summary_ch.json : %s\n', final.summary_ch_json_path);
    fprintf('  report_ch.md    : %s\n', final.report_ch_md_path);
end
