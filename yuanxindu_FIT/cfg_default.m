function cfg = cfg_default()
% cfg_default  返回 LS 远心度项目共享配置结构体 (v0.1.1).
%
%   cfg = cfg_default()
%
% 字段完整列表 严格 按 PROJECT_BACKGROUND.md v0.1.1 第 6 章.
% 拟合侧 / 仿真侧 / 集成侧 三方共用. 若集成侧 (validate_cfg.m) 有更严格的
% 字段验证, 本文件须配合更新.
%
% 拟合侧自身额外用到以下字段, 也已在此处提供 (在原 v0.1.1 列表基础上 增补,
% 不破坏其他字段):
%   - cfg.fit_edge_radial_step_pix    : 径向 profile 采样步长 (pix)
%   - cfg.fit_edge_min_grad_DN        : 梯度峰最小绝对强度 (DN/step)
% 上述两项纯属拟合实现细节, 若集成侧或仿真侧不需要, 可忽略.
%
% v0.1.1, 2026-05-19.

    %% --- 光学 ---
    cfg.M_dimless                          = -1;
    cfg.p_um_per_pix                       = 2.5;
    cfg.NA_obj_dimless                     = 0.068;
    cfg.NA_img_dimless                     = 0.068;
    cfg.lambda_um                          = 0.625;

    %% --- 传感器几何 ---
    cfg.sensor_width_pix                   = 5120;
    cfg.sensor_height_pix                  = 5120;
    cfg.sensor_center_u_pix                = 2560.5;
    cfg.sensor_center_v_pix                = 2560.5;

    %% --- A2 几何 (图纸已确认) ---
    cfg.A2_R_um                            = [15.6, 31.3, 62.5, 70.3, 117.2, 121.1, 250];
    cfg.A2_n_edges                         = 7;
    cfg.A2_edge_polarity_str               = {'dark_to_bright', 'bright_to_dark', ...
                                              'dark_to_bright', 'bright_to_dark', ...
                                              'dark_to_bright', 'bright_to_dark', ...
                                              'bright_to_dark'};
    % 注: 第 7 个边缘在几何上是黑→白 (r>250 是背景白), 此处条目仅作文档参考,
    % extract_radial_edges 内部按 S = B - I 后的实际梯度方向硬编码处理.

    %% --- z 扫描 ---
    cfg.z_nominal_mm                       = [-1.5, -1.0, -0.5, 0, 0.5, 1.0, 1.5];
    cfg.N_frame                            = 10;
    cfg.N_round                            = 1;
    cfg.N_frame_min                        = 3;
    cfg.N_z_min                            = 5;

    %% --- 仿真 ---
    cfg.sim_oversample                     = 10;
    cfg.sim_sub_pix_um                     = cfg.p_um_per_pix / cfg.sim_oversample;
    cfg.sim_default_window_pix             = 512;
    cfg.sim_default_bg_DN                  = 2500;
    cfg.sim_default_sigma_noise_DN         = 20;
    cfg.sim_default_seed                   = uint32(20260519);

    % PSF 模型参数 (v0.1.1, 见背景文档第 7 章)
    cfg.psf_airy_sigma_factor              = 0.42;
    cfg.psf_geom_disk_to_sigma_factor      = 0.5;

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

    % R5/R6 paired-edge 处理 (v0.1.1)
    cfg.fit_paired_indices                 = [5, 6];
    cfg.fit_paired_min_gap_pix             = 1.0;
    cfg.fit_paired_max_gap_pix             = 2.5;
    cfg.fit_paired_weight_factor           = 0.7;

    % --- 拟合侧 实现细节 增补字段 ---
    cfg.fit_edge_radial_step_pix           = 0.5;   % 径向 profile 采样步长 (pix)
    cfg.fit_edge_min_grad_DN               = 100;   % 梯度峰最小绝对强度 (DN / 1 pix 当量)

    %% --- background mask ---
    cfg.feature_mask_margin_pix            = 60;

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
