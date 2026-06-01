function res = run_pattern_telecentricity(pattern_name, field_uv, truth, cfg, opts)
% run_pattern_telecentricity  对单个 (pattern, field_point) 跑完整远心度反算流水线
%
%   res = run_pattern_telecentricity(pattern_name, field_uv, truth, cfg, opts)
%
% 流水线结构:
%   for round = 1:N_round
%     for z in z_list
%       for frame = 1:N_frame
%         simulate_feature_patch(spec, params) → 一张仿真 patch (含噪声/PSF/bg)
%         fit_feature_center(patch.I_DN, ...)  → 单帧拟合中心 (u_c, v_c, σ_u, σ_v, qc)
%       end
%       per_zpoint(N 帧结果)                   → 单 z 均值中心 + σ_repeat/σ_fit
%     end
%     per_feature_round(N 个 z 的 zres, 'object'|'image', cfg) → 单 round 的远心度 θ
%   end
%   global_synth(N_round 个 fres, cfg) → 最终 summary (含完整不确定度 budget + verdict)
%
% v0.1.2+ 改动:
%   - opts.N_z_min      默认 3 (cfg 默认 5 太严, 小 pattern 在大 |z| 拟合 fail
%                       导致 z 点不够; 放宽到 3 让 partial fail 仍能反算)
%   - opts.viz_level    'low' | 'mid' | 'high' (默认 'high')
%                         low : 仅统计图 (uz_vz / residuals / budget / sigma_cent)
%                         mid : + 代表 z (首/中/末) 的仿真图 + overlay
%                         high: + 全 z 仿真+overlay
%   - opts.viz_dir      保存图片目录 (非 low 时必需); 不设则不存
%   - res.diagnostics   包含 per_z_qc_rate / per_z_zres_pass / per_z_reasons /
%                       qc_reason_counts 用于诊断 fail 模式
%
% 输入:
%   pattern_name   char, 'A1'..'A4' (同心圆) | 'B1'..'B5' (十字线)
%   field_uv       struct, sensor 视场点坐标 (isolated 仿真中仅作 metadata):
%                    .u_sensor_pix    sensor u 坐标 (1-based pix)
%                    .v_sensor_pix    sensor v 坐标
%                    .field_id        序号 (1..N), 用于构造 zone_id_str = 'F<id>_<name>'
%   truth          struct, 共享真值 (9 patterns 共用一组):
%                    .theta_x_obj_truth_mrad   x 方向远心度 (物方)
%                    .theta_y_obj_truth_mrad   y 方向远心度 (物方)
%                    .stage_apparent_x_mrad    (可选) stage runout 真值 x, 默认 0
%                    .stage_apparent_y_mrad    (可选) stage runout 真值 y, 默认 0
%                    .test_mode_str            'object'|'image', 默认 'object'
%   cfg            struct, cfg_default 输出
%   opts           struct (可选), 字段:
%     .N_z           实际 z 点数, 默认 numel(cfg.z_nominal_mm) (=7)
%     .N_frame       每 z 仿真帧数, 默认 cfg.N_frame (=10)
%     .N_round       重复轮数, 默认 cfg.N_round (=1)
%     .seed_base     仿真种子基值, 默认 cfg.run_seed
%     .window_pix    ROI 大小覆盖; 默认 compute_feature_window_pix 自适应
%     .full_pipeline 默认 true; false 时跳过 global_synth (省时间)
%     .viz_level     'low'|'mid'|'high', 默认 'high'
%     .viz_dir       存图目录 (内部建 simulation/, overlay/ 子目录)
%     .N_z_min       per_feature_round 最少有效 z 点, 默认 3
%     .verbose       打印每 z 进度, 默认 false

    %% ========== 1. 解析 opts / truth, 填默认 ==========
    if nargin < 5, opts = struct(); end
    if ~isfield(opts, 'N_z'),           opts.N_z           = numel(cfg.z_nominal_mm); end
    if ~isfield(opts, 'N_frame'),       opts.N_frame       = cfg.N_frame;             end
    if ~isfield(opts, 'N_round'),       opts.N_round       = cfg.N_round;             end
    if ~isfield(opts, 'seed_base'),     opts.seed_base     = cfg.run_seed;            end
    if ~isfield(opts, 'window_pix'),    opts.window_pix    = [];                      end
    if ~isfield(opts, 'full_pipeline'), opts.full_pipeline = true;                    end
    if ~isfield(opts, 'viz_level'),     opts.viz_level     = 'high';                  end
    if ~isfield(opts, 'viz_dir'),       opts.viz_dir       = '';                      end
    if ~isfield(opts, 'N_z_min'),       opts.N_z_min       = 3;                       end
    if ~isfield(opts, 'verbose'),       opts.verbose       = false;                   end
    % Task 1: return_frame_results=true 时, res.all_frame_results 暴露全部单帧 (供
    % CSV writer / unit test 检查 truth_snapshot/alias 字段); 默认 false 不增内存.
    if ~isfield(opts, 'return_frame_results'), opts.return_frame_results = false;     end

    if ~isfield(truth, 'stage_apparent_x_mrad'), truth.stage_apparent_x_mrad = 0; end
    if ~isfield(truth, 'stage_apparent_y_mrad'), truth.stage_apparent_y_mrad = 0; end
    if ~isfield(truth, 'test_mode_str'),         truth.test_mode_str = 'object'; end
    test_mode_str = truth.test_mode_str;

    % Task 0: 二次校验 pipeline 模式开关 (legacy 默认值下无副作用)
    cfg = validate_pipeline_config(cfg);

    t_start = tic;

    %% ========== 2. 构造 feature_spec + 决定 ROI 大小 ==========
    feature_spec = build_feature_spec(pattern_name, cfg);

    if isempty(opts.window_pix)
        % 自适应: 按 pattern 几何 + PSF + bg margin 算
        [N_pix, win_info] = compute_feature_window_pix(feature_spec, cfg);
    else
        N_pix = opts.window_pix;
        win_info = struct('feature_extent_pix', NaN, 'psf_extent_pix', NaN, ...
                          'bg_margin_pix', NaN, 'half_width_pix', NaN, ...
                          'feature_name', pattern_name);
    end

    %% ========== 3. 构造 zone / feature 标识 ==========
    % zone_id_str 形如 'F02_A2', 用于 global_synth 按 (zone, feature) 分组.
    % feature_id 是整数 1..9, 与 cfg.grid_layout_3x3 顺序一致 (A1..A4=1..4, B1..B5=5..9).
    field_id = 0;
    if isfield(field_uv, 'field_id'), field_id = field_uv.field_id; end
    zone_id_str = sprintf('F%02d_%s', field_id, pattern_name);
    feature_id  = pattern_name_to_id(pattern_name);

    z_list = cfg.z_nominal_mm(1:opts.N_z);
    n_z    = numel(z_list);

    % 决定哪些 z 索引上存 simulation+overlay 图 (low=none, mid=3 个, high=全部)
    save_z_idx = decide_viz_z_idx(opts.viz_level, n_z);

    % per_feature_round 用的 cfg 副本: 放宽 N_z_min (不污染原 cfg)
    cfg_pfr = cfg;
    cfg_pfr.N_z_min = opts.N_z_min;

    %% ========== 4. 诊断累计器 (供报告/排错) ==========
    per_z_qc_rate    = zeros(n_z, 1);   % 每 z 的"帧 qc_pass 比例"
    per_z_pass       = false(n_z, 1);   % 每 z 的 zres.qc_pass (聚合后)
    per_z_reasons    = cell(n_z, 1);    % 每 z 的 unique qc_reasons (cell of strings)
    all_qc_reasons   = {};               % 全部帧 reasons (用于全局计数)

    all_fres = struct([]);
    all_frame_results_accum = struct([]);  % Task 1: 仅 opts.return_frame_results=true 时填

    %% ========== 5. 主循环: round × z × frame ==========

    for round_id = 1:opts.N_round
        all_zres = struct([]);
        for iz = 1:n_z
            z = z_list(iz);

            % ----- 5a. 计算真中心 (patch 内坐标) -----
            % 远心度 θ 在 |z| 不为 0 时导致 sensor 上的横向位移:
            %   object mode: 物方 1 mrad × z mm = 1 μm; 再乘 M 映射到 sensor (μm)
            %   image mode : 像方直接 θ × z (μm)
            if strcmp(test_mode_str, 'object')
                dx_obj_um = truth.theta_x_obj_truth_mrad * z;
                dy_obj_um = truth.theta_y_obj_truth_mrad * z;
                dx_sensor_um = cfg.M_dimless * dx_obj_um;
                dy_sensor_um = cfg.M_dimless * dy_obj_um;
            else
                dx_sensor_um = truth.theta_x_obj_truth_mrad * z;
                dy_sensor_um = truth.theta_y_obj_truth_mrad * z;
            end
            % 叠加 stage runout 真值 (跟焦运动的横向漂移, 也是 |z| 的线性函数)
            [dxr_um, dyr_um] = compute_stage_runout_truth(truth, z);
            dx_sensor_um = dx_sensor_um + dxr_um;
            dy_sensor_um = dy_sensor_um + dyr_um;
            % 转 patch 内坐标 (1-based, patch 中心 = N_pix/2)
            u_true = N_pix / 2 + dx_sensor_um / cfg.p_um_per_pix;
            v_true = N_pix / 2 + dy_sensor_um / cfg.p_um_per_pix;

            frame_results = struct([]);
            patch_for_viz = [];
            fr_for_viz    = [];

            % ----- 5b. 该 z 下 N_frame 次独立仿真+拟合 -----
            for fid = 1:opts.N_frame
                % 种子构造: 不同 (round, z, frame, feature) 给互不重叠的种子,
                % 保证统计独立 + 跑两次完全可复现
                seed = uint32(opts.seed_base + 1e7 * (round_id - 1) ...
                            + 1e4 * (iz - 1) + fid ...
                            + 1e6 * feature_id);
                % bg_tilt 这里写死 0 (isolated 仿真不需要 tilt;
                % 想测背景/几何/PSF 失配对算法的影响, 用 reliability/ 的 stress
                % 框架 (build_stress_params + run_sigma_model_probe))
                params = struct( ...
                    'u_true_pix',           u_true, ...
                    'v_true_pix',           v_true, ...
                    'z_defocus_mm',         z, ...
                    'bg_DN',                cfg.sim_default_bg_DN, ...
                    'bg_tilt_u_DN_per_pix', 0, ...
                    'bg_tilt_v_DN_per_pix', 0, ...
                    'sigma_noise_DN',       cfg.sim_default_sigma_noise_DN, ...
                    'window_size_pix',      N_pix, ...
                    'seed',                 seed);

                % 仿真: 生成 N_pix × N_pix 的灰度图 (含 PSF + 噪声 + bg)
                patch = simulate_feature_patch(feature_spec, params, cfg);

                % 拟合: 中心初值 = patch 几何中心 (不偷看真值, 与实测一致)
                fr = fit_feature_center(patch.I_DN, ...
                        N_pix / 2, N_pix / 2, feature_spec, cfg, z);

                % 补 per_zpoint / per_feature_round / global_synth 分组用的字段
                fr.zone_id_str   = zone_id_str;
                fr.feature_id    = feature_id;
                fr.round_id      = round_id;
                fr.test_mode_str = test_mode_str;

                % Task 1: truth 注入 + fit/QC alias (注入顺序: truth → fit alias → qc alias.
                % add_fit_alias_fields 依赖 attach_truth_snapshot 提供 has_truth/u_true_pix
                % 才能算 err_*. 三件套都不修改原 fit 字段, 只新增.)
                fr = attach_truth_snapshot(fr, patch, ...
                        'z_mm', z, 'pattern_id', pattern_name, ...
                        'feature_id', feature_id, 'round_id', round_id);
                fr = add_fit_alias_fields(fr);
                fr = add_algorithm_qc_alias_fields(fr);

                % Task 3 (shadow): cfg.estimator_mode != 'legacy' 时把 template
                % centroid fit 挂到 fr.diagnostics.template (不替换主结果);
                % legacy 模式下零开销 no-op, 保 bit-exact.
                fr = attach_template_shadow_fit(fr, patch, feature_spec, cfg, ...
                        z, N_pix / 2, N_pix / 2);

                frame_results = append_struct(frame_results, fr);
                all_qc_reasons{end+1, 1} = char(fr.qc_reason); %#ok<AGROW>

                % 留第一帧用于可视化 (代表帧, 不存全部 N_frame)
                if fid == 1 && round_id == 1
                    patch_for_viz = patch;
                    fr_for_viz    = fr;
                end
            end

            if opts.return_frame_results
                % 注意: frame_results 是 1xN_frame struct array, append_struct 只支持
                % 标量 item, 所以这里走原生横向 concat. 字段集一致由三件套保证.
                if isempty(all_frame_results_accum)
                    all_frame_results_accum = frame_results;
                else
                    all_frame_results_accum = [all_frame_results_accum, frame_results]; %#ok<AGROW>
                end
            end

            % ----- 5c. 单 z 诊断 + 聚合到 per_zpoint -----
            qc_arr = [frame_results.qc_pass];
            per_z_qc_rate(iz) = mean(double(qc_arr));
            reasons_this_z = unique({frame_results.qc_reason});
            per_z_reasons{iz} = reasons_this_z;

            % per_zpoint: 均值中心 + σ_repeat(跨帧 std/√N) + σ_fit(算法自报均值)
            zres = per_zpoint(frame_results, cfg);
            zres.z_nominal_mm = z;
            zres.z_actual_mm  = z;

            % Task 7: pattern×z acceptance gate (默认 off → bit-exact)。分类记入
            % zres.acceptance_*; on 时 Reject 跳过该 z, LowWeight 放大 σ_wls 降权。
            zres.acceptance_class  = 'Pass';
            zres.acceptance_reason = 'ok';
            if cfg.use_pattern_z_acceptance
                [zres.acceptance_class, zres.acceptance_reason] = ...
                    lookup_pattern_z_acceptance(pattern_name, z, cfg);
                if strcmp(zres.acceptance_class, 'Reject')
                    per_z_pass(iz) = false;
                    if opts.verbose
                        fprintf('    z=%+5.2f mm: acceptance=Reject (%s) → 跳过该 z\n', ...
                            z, zres.acceptance_reason);
                    end
                    continue;   % 不进 all_zres → 不进 WLS
                elseif strcmp(zres.acceptance_class, 'LowWeight') && zres.qc_pass
                    m = cfg.lowweight_sigma_multiplier;
                    zres.sigma_u_mean_wls_pix = zres.sigma_u_mean_wls_pix * m;
                    zres.sigma_v_mean_wls_pix = zres.sigma_v_mean_wls_pix * m;
                end
            end

            all_zres = append_struct(all_zres, zres);
            per_z_pass(iz) = zres.qc_pass;

            % 存代表帧的仿真+overlay 图 (仅 round 1 + 在 save_z_idx 内)
            if round_id == 1 && ~strcmp(opts.viz_level, 'low') ...
                    && ~isempty(opts.viz_dir) && ismember(iz, save_z_idx)
                save_per_z_viz(patch_for_viz, fr_for_viz, feature_spec, ...
                    cfg, z, zone_id_str, opts.viz_dir);
            end

            if opts.verbose
                fprintf('    z=%+5.2f mm: qc_pass=%.0f%%, zres qc=%s\n', ...
                    z, 100 * per_z_qc_rate(iz), ...
                    ternary(zres.qc_pass, 'PASS', ['FAIL:' zres.qc_reason]));
            end
        end

        fres = per_feature_round(all_zres, test_mode_str, cfg_pfr);
        all_fres = append_struct(all_fres, fres);

        if opts.verbose
            if fres.qc_pass
                fprintf('  round %d: θ_x=%.4f, θ_y=%.4f mrad (qc PASS, N_z=%d)\n', ...
                    round_id, fres.theta_x_raw_mrad, fres.theta_y_raw_mrad, ...
                    fres.N_z_used);
            else
                fprintf('  round %d qc FAIL: %s\n', round_id, fres.qc_reason);
            end
        end
    end  % end round loop

    %% ========== 6. 流水线终点: global_synth (合成最终 summary) ==========
    % 单 round 时退化为 pass-through (median=该 round 值, σ_repeat=0),
    % 但 budget 表和 verdict 仍会算出来. 跑一遍开销可忽略.
    if opts.full_pipeline
        summary = global_synth(all_fres, cfg_pfr);
    else
        summary = [];
    end

    %% ========== 7. 诊断: qc reason 频次直方图 ==========
    % 把所有 frame 的 qc_reason 字符串按 unique 计数, 字段名经 sanitize 处理
    % (替换非法字符为下划线), 便于报告里直接以 fieldnames 列出
    [unique_reasons, ~, ic_r] = unique(all_qc_reasons);
    reason_counts = accumarray(ic_r, 1);
    qc_counts = struct();
    for k = 1:numel(unique_reasons)
        key = sanitize_field(unique_reasons{k});
        qc_counts.(key) = reason_counts(k);
    end

    %% ========== 8. 打包输出 res struct ==========
    res = struct();
    res.pattern_name   = pattern_name;
    res.field_uv       = field_uv;
    res.feature_spec   = feature_spec;
    res.window_pix     = N_pix;
    res.window_info    = win_info;
    res.test_mode_str  = test_mode_str;
    res.zone_id_str    = zone_id_str;
    res.feature_id     = feature_id;
    res.truth          = truth;
    res.all_fres       = all_fres;
    res.all_zres_last_round = all_zres;   % 给绘图用 (最后一轮的 per_zpoint 结果)
    res.summary        = summary;
    res.opts_used      = opts;
    % Task 1: opts.return_frame_results=true 时暴露所有单帧 frame_result
    % (含 truth_snapshot / u_fit_pix / err_u_pix / sigma_used_u_pix 等 alias 字段).
    % 默认 false, 不影响现有调用者内存占用.
    if opts.return_frame_results
        res.all_frame_results = all_frame_results_accum;
    end

    res.diagnostics = struct( ...
        'z_list_mm',            z_list, ...
        'per_z_qc_rate',        per_z_qc_rate, ...
        'per_z_zres_pass',      per_z_pass, ...
        'per_z_reasons',        {per_z_reasons}, ...
        'qc_reason_counts',     qc_counts, ...
        'N_z_min_used',         opts.N_z_min);

    % 反算结果便利字段 (qc_pass 时填实值, 否则填 NaN)
    % 注: u_kx_pix_per_mm 是斜率 k_x 的"不确定度" (前缀 u_ = uncertainty),
    %     不是 u-方向的斜率值. theta_x_raw_mrad 才是 x-方向远心度真值.
    if ~isempty(all_fres) && all_fres(1).qc_pass
        res.theta_x_recovered_mrad = all_fres(1).theta_x_raw_mrad;
        res.theta_y_recovered_mrad = all_fres(1).theta_y_raw_mrad;
        res.theta_recovered_mrad   = hypot(res.theta_x_recovered_mrad, ...
                                           res.theta_y_recovered_mrad);
        % 把 σ_k (pix/mm) 转 σ_θ (mrad): 乘灵敏度 = p_um_per_pix / |M|
        res.sigma_theta_x_mrad     = wls_slope_to_theta_sigma( ...
                                       all_fres(1).u_kx_pix_per_mm, cfg, test_mode_str);
        res.sigma_theta_y_mrad     = wls_slope_to_theta_sigma( ...
                                       all_fres(1).u_ky_pix_per_mm, cfg, test_mode_str);
        res.qc_pass     = true;
        res.qc_reason   = all_fres(1).qc_reason;
    else
        res.theta_x_recovered_mrad = NaN;
        res.theta_y_recovered_mrad = NaN;
        res.theta_recovered_mrad   = NaN;
        res.sigma_theta_x_mrad     = NaN;
        res.sigma_theta_y_mrad     = NaN;
        res.qc_pass     = false;
        if isempty(all_fres)
            res.qc_reason = 'no_rounds_run';
        else
            res.qc_reason = all_fres(1).qc_reason;
        end
    end

    if opts.full_pipeline && ~isempty(summary)
        res.verdict_str = summary.verdict_mode_str;
    else
        res.verdict_str = '';
    end

    res.elapsed_s = toc(t_start);

    % Task 1C: 当 viz_dir 已设, 同时写一份 per-pattern summary.json
    % (与现有 PNG/CSV 输出位置一致, 供报告/CI 消费)
    if ~isempty(opts.viz_dir)
        try
            write_summary_json(res, fullfile(opts.viz_dir, 'summary.json'), cfg);
        catch err
            warning('run_pattern_telecentricity:summary_json_write', ...
                'summary.json write failed: %s', err.message);
        end
        % Task 1D: 中文报告 (summary_ch.json + report_ch.md)
        try
            write_chinese_report(res, opts.viz_dir, cfg);
        catch err
            warning('run_pattern_telecentricity:chinese_report_write', ...
                'chinese report write failed: %s', err.message);
        end
    end
end


% =================================================================
function fid = pattern_name_to_id(pname)
    map = struct('A1',1,'A2',2,'A3',3,'A4',4,'B1',5,'B2',6,'B3',7,'B4',8,'B5',9);
    if ~isfield(map, pname)
        error('run_pattern_telecentricity:bad_pattern', ...
              'unknown pattern_name %s', pname);
    end
    fid = map.(pname);
end


function sig_theta = wls_slope_to_theta_sigma(u_k_pix_per_mm, cfg, test_mode_str)
    if strcmp(test_mode_str, 'object')
        sig_theta = abs(u_k_pix_per_mm * cfg.p_um_per_pix / cfg.M_dimless);
    else
        sig_theta = abs(u_k_pix_per_mm * cfg.p_um_per_pix);
    end
end


function idx = decide_viz_z_idx(viz_level, n_z)
% 决定要在哪些 z 索引上存仿真+overlay 图
    switch viz_level
        case 'low'
            idx = [];
        case 'mid'
            % 首 / 中 / 末
            idx = unique([1, max(1, round(n_z / 2)), n_z]);
        case 'high'
            idx = 1:n_z;
        otherwise
            error('run_pattern_telecentricity:bad_viz_level', ...
                'viz_level must be ''low''|''mid''|''high'', got %s', viz_level);
    end
end


function save_per_z_viz(patch, fr, feature_spec, cfg, z, zone_id_str, viz_dir)
% 存一张仿真图 + 一张 overlay 图
    sim_dir = fullfile(viz_dir, 'simulation');
    ovl_dir = fullfile(viz_dir, 'overlay');
    if ~exist(sim_dir, 'dir'), mkdir(sim_dir); end
    if ~exist(ovl_dir, 'dir'), mkdir(ovl_dir); end

    z_tag = sprintf('z%+05.2f', z);
    z_tag = strrep(z_tag, '.', 'p');
    z_tag = strrep(z_tag, '+', 'pos');
    z_tag = strrep(z_tag, '-', 'neg');
    z_tag = strrep(z_tag, ' ', '_');

    sim_path = fullfile(sim_dir, sprintf('sim_%s_%s.png', zone_id_str, z_tag));
    ovl_path = fullfile(ovl_dir, sprintf('ovl_%s_%s.png', zone_id_str, z_tag));

    save_simulation_with_overlay(patch, fr, feature_spec, cfg, z, ...
        sim_path, ovl_path);
end


function key = sanitize_field(s)
% 把 reason 字符串转成合法的 MATLAB 字段名
    s = char(s);
    s = regexprep(s, '[^A-Za-z0-9_]', '_');
    if isempty(s), s = 'unknown'; end
    if ~isstrprop(s(1), 'alpha'), s = ['r_' s]; end
    if numel(s) > 60, s = s(1:60); end
    key = s;
end


function s = ternary(cond, a, b)
    if cond, s = a; else, s = b; end
end


function arr = append_struct(arr, item)
    if isempty(arr)
        arr = item;
    else
        arr(end+1) = item;
    end
end
