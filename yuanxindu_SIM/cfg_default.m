function cfg = cfg_default()
% cfg_default - LS 远心度测试三任务共享配置 (v0.1.1)
%
% 严格按 PROJECT_BACKGROUND.md 第 6 章. 所有字段都被三方 prompt 使用,
% 不可省略. validate_cfg.m (集成侧) 必须检查每个字段存在性.
%
% 用法:
%   cfg = cfg_default();
%
% 硬性规则 (第 11 章):
%   - 所有变量带单位后缀
%   - 所有阈值来自 cfg, 不在函数体内写魔法数
%   - 1-based 坐标

%% --- 光学 ---
cfg.M_dimless                          = -1;        % LS 双远心镜筒倒像
cfg.p_um_per_pix                       = 2.5;       % GMAX0505 像素间距
cfg.NA_obj_dimless                     = 0.068;     % 物方 NA
cfg.NA_img_dimless                     = 0.068;     % 像方 NA
cfg.lambda_um                          = 0.625;     % 中心波长 (红光)

%% --- 传感器几何 ---
cfg.sensor_width_pix                   = 5120;
cfg.sensor_height_pix                  = 5120;
cfg.sensor_center_u_pix                = 2560.5;
cfg.sensor_center_v_pix                = 2560.5;

%% --- A2 几何 (RTS3Ee-P 图纸已确认) ---
cfg.A2_R_um                            = [15.6, 31.3, 62.5, 70.3, 117.2, 121.1, 250];
cfg.A2_n_edges                         = 7;
cfg.A2_edge_polarity_str               = {'dark_to_bright', 'bright_to_dark', ...
                                          'dark_to_bright', 'bright_to_dark', ...
                                          'dark_to_bright', 'bright_to_dark', ...
                                          'bright_to_dark'};

%% --- z 扫描 ---
cfg.z_nominal_mm                       = [-1.5, -1.0, -0.5, 0, 0.5, 1.0, 1.5];
cfg.N_frame                            = 10;
cfg.N_round                            = 1;
cfg.N_frame_min                        = 3;
cfg.N_z_min                            = 5;

%% --- 仿真 ---
cfg.sim_oversample                     = 10;        % 超采样因子
cfg.sim_sub_pix_um                     = cfg.p_um_per_pix / cfg.sim_oversample;  % 0.25 μm
cfg.sim_default_window_pix             = 512;
cfg.sim_default_bg_DN                  = 2500;
cfg.sim_default_sigma_noise_DN         = 20;
cfg.sim_default_seed                   = uint32(20260519);

% PSF 模型参数 (第 7 章)
cfg.psf_airy_sigma_factor              = 0.42;   % Airy 经验 Gaussian 等效系数
                                                  % σ_Airy ≈ factor × r_Airy
                                                  % v0.1 用 0.42 (峰值匹配准则)
                                                  % 注意: 不是严格 Airy 二阶矩

cfg.psf_geom_disk_to_sigma_factor      = 0.5;    % 几何离焦圆盘 second-moment
                                                  % equivalent Gaussian 单轴 σ:
                                                  % σ_geo = R_geo × 0.5
                                                  % (uniform disk 单轴二阶矩 R²/4)

%% --- 拟合 ---
cfg.fit_window_pix                     = 512;
cfg.fit_bg_order                       = 1;
cfg.fit_bg_residual_upgrade_DN         = 50;
cfg.fit_huber_c_factor                 = 1.345;
cfg.fit_huber_max_iter                 = 50;
cfg.fit_huber_tol                      = 1e-6;
cfg.fit_lsqnonlin_max_iter             = 200;
cfg.fit_lsqnonlin_tol_x                = 1e-8;
cfg.fit_lsqnonlin_tol_fun              = 1e-8;
cfg.fit_edge_num_angles                = 720;
cfg.fit_edge_search_half_width_pix     = 5;
cfg.fit_edge_parabola_half_width_pix   = 1;
cfg.fit_min_rings_required             = 4;
cfg.fit_min_bg_points                  = 1000;

% R5/R6 paired-edge (第 9 章)
cfg.fit_paired_indices                 = [5, 6];
cfg.fit_paired_min_gap_pix             = 1.0;
cfg.fit_paired_max_gap_pix             = 2.5;
cfg.fit_paired_weight_factor           = 0.7;

%% --- background mask ---
cfg.feature_mask_margin_pix            = 60;        % 覆盖 z=±1.5 mm 最坏 PSF

%% --- QC ---
cfg.qc_boundary_margin_pix             = 20;
cfg.qc_saturation_DN                   = 4000;
cfg.qc_rms_fit_max_pix                 = 0.3;
cfg.qc_sigma_center_max_pix            = 0.1;

%% --- 集成层 ---
cfg.three_sigma_trim_factor            = 3.0;
cfg.autocorr_min_N                     = 5;
cfg.autocorr_rho_gate                  = 0.2;
cfg.sigma_center_mean_gate_pix         = 0.02;
cfg.sigma_mean_combine_str             = 'max';
cfg.sigma_floor_pix                    = 1e-4;
cfg.rms_resid_gate_pix                 = 0.10;
cfg.max_resid_gate_pix                 = 0.30;

% WLS
cfg.fit_qr_rcond_min                   = 1e-12;
cfg.chi2_red_warning_threshold         = 5.0;

%% --- 不确定度 ---
cfg.theta_zero_floor_mrad              = 1e-3;
cfg.u_stage_residual_x_mrad            = 0.0;
cfg.u_stage_residual_y_mrad            = 0.0;
cfg.stage_runout_mode_str              = 'included_in_apparent';

%% --- 产品规范 ---
cfg.theta_spec_mrad                    = 0.20;
cfg.U_raw_target_k2_mrad               = 0.05;

%% --- 输出路径 ---
cfg.output_dir_base                    = 'output';
cfg.test_output_dir_base               = 'output/test_artifacts';

%% --- 通用 ---
cfg.run_seed                           = uint32(20260519);

end
