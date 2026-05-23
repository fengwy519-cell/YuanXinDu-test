function res = run_pattern_telecentricity(pattern_name, field_uv, truth, cfg, opts)
% run_pattern_telecentricity  对单个 (pattern, field_point) 跑完整远心度反算流水线
%
%   res = run_pattern_telecentricity(pattern_name, field_uv, truth, cfg, opts)
%
% v0.1.2+ 改动:
%   - opts.N_z_min      默认 3 (cfg 默认 5 太严, 小 pattern 撑不到 5 个 z)
%   - opts.viz_level    'low' | 'mid' | 'high' (默认 'high')
%                         low : 仅统计图 (uz_vz / residuals / budget / sigma_cent)
%                         mid : + 代表 z (首/中/末) 的仿真图 + overlay
%                         high: + 全 z 仿真+overlay
%   - opts.viz_dir      保存图片目录 (非 low 时必需). 不设则不存
%   - res.diagnostics   含 per_z_qc / per_frame_qc_reason_counts
%
% 输入:
%   pattern_name   char, 'A1'|...|'A4'|'B1'|...|'B5'
%   field_uv       struct: .u_sensor_pix .v_sensor_pix .field_id
%   truth          struct: .theta_x_obj_truth_mrad .theta_y_obj_truth_mrad
%                          .stage_apparent_x_mrad .stage_apparent_y_mrad
%                          .test_mode_str
%   cfg            struct, cfg_default
%   opts           struct (可选):
%     .N_z, .N_frame, .N_round   覆盖 cfg 默认
%     .seed_base                 默认 cfg.run_seed
%     .window_pix                覆盖自适应窗口
%     .full_pipeline             默认 true; false 时停在 per_feature_round
%     .viz_level                 默认 'high'
%     .viz_dir                   存图目录 (含 simulation/, overlay/ 子目录)
%     .N_z_min                   per_feature_round 最少 z 点, 默认 3
%     .verbose                   默认 false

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

    if ~isfield(truth, 'stage_apparent_x_mrad'), truth.stage_apparent_x_mrad = 0; end
    if ~isfield(truth, 'stage_apparent_y_mrad'), truth.stage_apparent_y_mrad = 0; end
    if ~isfield(truth, 'test_mode_str'),         truth.test_mode_str = 'object'; end
    test_mode_str = truth.test_mode_str;

    t_start = tic;

    feature_spec = build_feature_spec(pattern_name, cfg);

    if isempty(opts.window_pix)
        [N_pix, win_info] = compute_feature_window_pix(feature_spec, cfg);
    else
        N_pix = opts.window_pix;
        win_info = struct('feature_extent_pix', NaN, 'psf_extent_pix', NaN, ...
                          'bg_margin_pix', NaN, 'half_width_pix', NaN, ...
                          'feature_name', pattern_name);
    end

    field_id = 0;
    if isfield(field_uv, 'field_id'), field_id = field_uv.field_id; end
    zone_id_str = sprintf('F%02d_%s', field_id, pattern_name);
    feature_id  = pattern_name_to_id(pattern_name);

    z_list = cfg.z_nominal_mm(1:opts.N_z);
    n_z    = numel(z_list);

    % 决定哪些 z 要存可视化
    save_z_idx = decide_viz_z_idx(opts.viz_level, n_z);

    % per_feature_round 使用的 cfg 副本 (放宽 N_z_min)
    cfg_pfr = cfg;
    cfg_pfr.N_z_min = opts.N_z_min;

    % 诊断累计器
    per_z_qc_rate    = zeros(n_z, 1);   % 每 z 帧 qc_pass 比例
    per_z_pass       = false(n_z, 1);   % 每 z 的 zres qc_pass
    per_z_reasons    = cell(n_z, 1);    % 每 z 的 reasons (cell of strings)
    all_qc_reasons   = {};               % 全部帧 reasons 用于计数

    all_fres = struct([]);

    for round_id = 1:opts.N_round
        all_zres = struct([]);
        for iz = 1:n_z
            z = z_list(iz);

            % 真中心 (patch 内坐标, 含 θ·z + stage runout)
            if strcmp(test_mode_str, 'object')
                dx_obj_um = truth.theta_x_obj_truth_mrad * z;
                dy_obj_um = truth.theta_y_obj_truth_mrad * z;
                dx_sensor_um = cfg.M_dimless * dx_obj_um;
                dy_sensor_um = cfg.M_dimless * dy_obj_um;
            else
                dx_sensor_um = truth.theta_x_obj_truth_mrad * z;
                dy_sensor_um = truth.theta_y_obj_truth_mrad * z;
            end
            [dxr_um, dyr_um] = compute_stage_runout_truth(truth, z);
            dx_sensor_um = dx_sensor_um + dxr_um;
            dy_sensor_um = dy_sensor_um + dyr_um;

            u_true = N_pix / 2 + dx_sensor_um / cfg.p_um_per_pix;
            v_true = N_pix / 2 + dy_sensor_um / cfg.p_um_per_pix;

            frame_results = struct([]);
            patch_for_viz = [];
            fr_for_viz    = [];

            for fid = 1:opts.N_frame
                seed = uint32(opts.seed_base + 1e7 * (round_id - 1) ...
                            + 1e4 * (iz - 1) + fid ...
                            + 1e6 * feature_id);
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

                patch = simulate_feature_patch(feature_spec, params, cfg);

                fr = fit_feature_center(patch.I_DN, ...
                        N_pix / 2, N_pix / 2, feature_spec, cfg, z);

                fr.zone_id_str   = zone_id_str;
                fr.feature_id    = feature_id;
                fr.round_id      = round_id;
                fr.test_mode_str = test_mode_str;

                frame_results = append_struct(frame_results, fr);
                all_qc_reasons{end+1, 1} = char(fr.qc_reason); %#ok<AGROW>

                if fid == 1 && round_id == 1
                    patch_for_viz = patch;
                    fr_for_viz    = fr;
                end
            end

            % 诊断: 该 z 的 frame qc_pass 比例
            qc_arr = [frame_results.qc_pass];
            per_z_qc_rate(iz) = mean(double(qc_arr));
            % 收集 unique qc_reasons for this z
            reasons_this_z = unique({frame_results.qc_reason});
            per_z_reasons{iz} = reasons_this_z;

            zres = per_zpoint(frame_results, cfg);
            zres.z_nominal_mm = z;
            zres.z_actual_mm  = z;
            all_zres = append_struct(all_zres, zres);
            per_z_pass(iz) = zres.qc_pass;

            % 可视化 (仅 round 1, 不要存每 round 的重复图)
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
    end

    % 流水线终点
    if opts.full_pipeline
        summary = global_synth(all_fres, cfg_pfr);
    else
        summary = [];
    end

    % --- diagnostics: qc reason 频次表 ---
    [unique_reasons, ~, ic_r] = unique(all_qc_reasons);
    reason_counts = accumarray(ic_r, 1);
    qc_counts = struct();
    for k = 1:numel(unique_reasons)
        key = sanitize_field(unique_reasons{k});
        qc_counts.(key) = reason_counts(k);
    end

    % --- 打包输出 ---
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

    res.diagnostics = struct( ...
        'z_list_mm',            z_list, ...
        'per_z_qc_rate',        per_z_qc_rate, ...
        'per_z_zres_pass',      per_z_pass, ...
        'per_z_reasons',        {per_z_reasons}, ...
        'qc_reason_counts',     qc_counts, ...
        'N_z_min_used',         opts.N_z_min);

    if ~isempty(all_fres) && all_fres(1).qc_pass
        res.theta_x_recovered_mrad = all_fres(1).theta_x_raw_mrad;
        res.theta_y_recovered_mrad = all_fres(1).theta_y_raw_mrad;
        res.theta_recovered_mrad   = hypot(res.theta_x_recovered_mrad, ...
                                           res.theta_y_recovered_mrad);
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
