function res = run_pattern_telecentricity(pattern_name, field_uv, truth, cfg, opts)
% run_pattern_telecentricity  对单个 (pattern, field_point) 跑完整远心度反算流水线
%
%   res = run_pattern_telecentricity(pattern_name, field_uv, truth, cfg, opts)
%
% v0.1.1+ 多 pattern 远心度反算的核心入口. 把端到端流程从 run_end_to_end_demo
% 抽出, 参数化 pattern 类型与视场点位置, 仿真+拟合+反算独立跑, 不与其他 pattern
% 合成. 走完整流水线 per_zpoint → per_feature_round → global_synth, 得到 θ +
% 完整不确定度 budget + PASS/FAIL verdict.
%
% 输入:
%   pattern_name   char, 'A1'|...|'A4'|'B1'|...|'B5'
%   field_uv       struct, sensor 坐标 (用作 metadata, isolated 仿真不影响结果):
%                    .u_sensor_pix
%                    .v_sensor_pix
%                    .field_id        (可选, 用于 zone_id_str)
%   truth          struct, 9 patterns 共享真值:
%                    .theta_x_obj_truth_mrad
%                    .theta_y_obj_truth_mrad
%                    .stage_apparent_x_mrad    (可选, 默认 0)
%                    .stage_apparent_y_mrad    (可选, 默认 0)
%                    .test_mode_str            (可选, 默认 'object')
%   cfg            struct, cfg_default
%   opts           struct (可选):
%     .N_z           覆盖 cfg.z_nominal_mm 数量 (默认全用)
%     .N_frame       覆盖 cfg.N_frame
%     .N_round       覆盖 cfg.N_round
%     .seed_base     uint32 (默认 cfg.run_seed)
%     .window_pix    覆盖自适应窗口 (可选, 否则用 compute_feature_window_pix)
%     .full_pipeline logical, 默认 true; false 时停在 per_feature_round
%     .verbose       logical, 默认 false
%
% 输出 res struct:
%   .pattern_name
%   .field_uv
%   .feature_spec                  build_feature_spec 输出
%   .window_pix                    实际使用的窗口
%   .test_mode_str
%   .zone_id_str                   sprintf('F%02d_%s', field_id, pattern_name)
%   .feature_id                    pattern → integer 编码
%   .truth                         传入的 truth 副本
%   .all_fres                      [N_round x 1] per_feature_round 结果
%   .summary                       global_synth 输出 (含 budget + verdict);
%                                   opts.full_pipeline=false 时为 []
%   .theta_x_recovered_mrad        all_fres(1).theta_x_raw_mrad (单 round) 或 summary 中位数
%   .theta_y_recovered_mrad
%   .theta_recovered_mrad          hypot
%   .sigma_theta_x_mrad
%   .sigma_theta_y_mrad
%   .qc_pass                       all_fres(1).qc_pass
%   .qc_reason
%   .verdict_str                   summary.verdict_mode_str (若 full_pipeline)
%   .elapsed_s

    if nargin < 5, opts = struct(); end
    if ~isfield(opts, 'N_z'),           opts.N_z           = numel(cfg.z_nominal_mm); end
    if ~isfield(opts, 'N_frame'),       opts.N_frame       = cfg.N_frame;             end
    if ~isfield(opts, 'N_round'),       opts.N_round       = cfg.N_round;             end
    if ~isfield(opts, 'seed_base'),     opts.seed_base     = cfg.run_seed;            end
    if ~isfield(opts, 'window_pix'),    opts.window_pix    = [];                      end
    if ~isfield(opts, 'full_pipeline'), opts.full_pipeline = true;                    end
    if ~isfield(opts, 'verbose'),       opts.verbose       = false;                   end

    % truth 默认填充
    if ~isfield(truth, 'stage_apparent_x_mrad'), truth.stage_apparent_x_mrad = 0; end
    if ~isfield(truth, 'stage_apparent_y_mrad'), truth.stage_apparent_y_mrad = 0; end
    if ~isfield(truth, 'test_mode_str'),         truth.test_mode_str = 'object'; end
    test_mode_str = truth.test_mode_str;

    t_start = tic;

    % --- feature spec + window ---
    feature_spec = build_feature_spec(pattern_name, cfg);

    if isempty(opts.window_pix)
        [N_pix, win_info] = compute_feature_window_pix(feature_spec, cfg);
    else
        N_pix = opts.window_pix;
        win_info = struct('feature_extent_pix', NaN, 'psf_extent_pix', NaN, ...
                          'bg_margin_pix', NaN, 'half_width_pix', NaN, ...
                          'feature_name', pattern_name);
    end

    % --- zone / feature 标识 ---
    field_id = 0;
    if isfield(field_uv, 'field_id'), field_id = field_uv.field_id; end
    zone_id_str = sprintf('F%02d_%s', field_id, pattern_name);
    feature_id  = pattern_name_to_id(pattern_name);

    % --- z 列表 ---
    z_list = cfg.z_nominal_mm(1:opts.N_z);

    % --- 主循环: N_round × N_z × N_frame ---
    all_fres = struct([]);

    for round_id = 1:opts.N_round
        all_zres = struct([]);
        for iz = 1:numel(z_list)
            z = z_list(iz);

            % 真中心 (patch 内坐标): 中心 + θ·z 位移 + stage runout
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

                % 中心初值: patch 几何中心 (不偷看真值)
                fr = fit_feature_center(patch.I_DN, ...
                        N_pix / 2, N_pix / 2, feature_spec, cfg, z);

                fr.zone_id_str   = zone_id_str;
                fr.feature_id    = feature_id;
                fr.round_id      = round_id;
                fr.test_mode_str = test_mode_str;

                frame_results = append_struct(frame_results, fr);
            end

            zres = per_zpoint(frame_results, cfg);
            zres.z_nominal_mm = z;
            zres.z_actual_mm  = z;
            all_zres = append_struct(all_zres, zres);

            if opts.verbose
                fprintf('    z=%+5.2f mm: qc_pass=%.0f%%, mean σ_u=%.4f\n', ...
                    z, 100 * mean([frame_results.qc_pass]), ...
                    mean([frame_results.sigma_center_u_pix], 'omitnan'));
            end
        end

        fres = per_feature_round(all_zres, test_mode_str, cfg);
        all_fres = append_struct(all_fres, fres);

        if opts.verbose
            if fres.qc_pass
                fprintf('  round %d: θ_x=%.4f, θ_y=%.4f mrad (qc PASS)\n', ...
                    round_id, fres.theta_x_raw_mrad, fres.theta_y_raw_mrad);
            else
                fprintf('  round %d qc FAIL: %s\n', round_id, fres.qc_reason);
            end
        end
    end

    % --- 流水线终点: global_synth 或停在 per_feature_round ---
    if opts.full_pipeline
        summary = global_synth(all_fres, cfg);
    else
        summary = [];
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
    res.summary        = summary;
    res.opts_used      = opts;

    % 反算结果汇总: 单 round 取 fres, 多 round 取 summary 中位数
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


% ============================================================
function fid = pattern_name_to_id(pname)
% A1..A4=1..4, B1..B5=5..9 (与 grid_layout 序号一致)
    map = struct('A1',1,'A2',2,'A3',3,'A4',4,'B1',5,'B2',6,'B3',7,'B4',8,'B5',9);
    if ~isfield(map, pname)
        error('run_pattern_telecentricity:bad_pattern', ...
              'unknown pattern_name %s', pname);
    end
    fid = map.(pname);
end


function sig_theta = wls_slope_to_theta_sigma(u_k_pix_per_mm, cfg, test_mode_str)
% u_k_pix_per_mm 是 per_feature_round 给的 k 不确定度 (pix/mm), 转 mrad.
% 单位换算: θ_mrad = k_pix_per_mm × p_um_per_pix × 1000 (μm/mm) × ... 公式同
% per_feature_round.m 第 11 步, 这里复刻 sigma 部分.
% object mode: θ_obj = k_pix_per_mm × p_um_per_pix / M_dimless / 1000 × 1000 (mrad)
%            = k × p / M  (单位约: pix/mm × μm/pix / dimless = μm/mm = mrad)
% image  mode: θ_img = k × p / 1000 × 1000 = k × p mrad/mm 等价化简
    if strcmp(test_mode_str, 'object')
        sig_theta = abs(u_k_pix_per_mm * cfg.p_um_per_pix / cfg.M_dimless);
    else
        sig_theta = abs(u_k_pix_per_mm * cfg.p_um_per_pix);
    end
end


function arr = append_struct(arr, item)
    if isempty(arr)
        arr = item;
    else
        arr(end+1) = item;
    end
end
