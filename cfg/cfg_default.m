function cfg = cfg_default()
% cfg_default  返回 LS 远心度测试 v0.1.1 默认配置
%
% 用法:
%   cfg = cfg_default();
%
% 说明:
%   所有字段严格按 PROJECT_BACKGROUND.md v0.1.1 第 6 章定义.
%   字段顺序按背景文档章节组织, 每个字段后含中文单位/物理意义注释.
%   任何字段都不可省略, validate_cfg 会做完整性检查.
%
% v0.1.1 变更:
%   - 新增 cfg.psf_geom_disk_to_sigma_factor (几何离焦圆盘二阶矩等效)
%   - 新增 cfg.fit_paired_indices/min_gap_pix/max_gap_pix/weight_factor (R5/R6 配对边)
%   - 新增 cfg.fit_qr_rcond_min, cfg.chi2_red_warning_threshold (WLS QR 分解)
%   - 新增 cfg.sigma_floor_pix, cfg.sigma_mean_combine_str (sigma 合成)
%   - 新增 cfg.u_stage_residual_x/y_mrad, cfg.stage_runout_mode_str (stage runout)
%   - 新增 cfg.theta_zero_floor_mrad (theta 近零保守合成)
%   - 新增 cfg.output_dir_base, cfg.test_output_dir_base (输出路径参数化)

cfg = struct();

%% --- 光学 ---
cfg.M_dimless                          = -1;        % 远心镜筒放大率 (M=-1 为倒像), 无量纲
cfg.p_um_per_pix                       = 2.5;       % GMAX0505 像素间距 (μm/pix)
cfg.NA_obj_dimless                     = 0.068;     % 物方数值孔径
cfg.NA_img_dimless                     = 0.068;     % 像方数值孔径 (双远心 = NA_obj)
cfg.lambda_um                          = 0.625;     % 主波长 (μm)

%% --- 传感器几何 ---
cfg.sensor_width_pix                   = 5120;      % GMAX0505 横向像素数
cfg.sensor_height_pix                  = 5120;      % GMAX0505 纵向像素数
cfg.sensor_center_u_pix                = 2560.5;    % 传感器中心 u (1-based)
cfg.sensor_center_v_pix                = 2560.5;    % 传感器中心 v (1-based)

%% --- A2 几何 (图纸已确认) ---
cfg.A2_R_um                            = [15.6, 31.3, 62.5, 70.3, 117.2, 121.1, 250];
                                                    % 7 个同心圆边缘半径 (μm), 单调递增
cfg.A2_n_edges                         = 7;         % 边缘数
cfg.A2_edge_polarity_str               = {'dark_to_bright', 'bright_to_dark', ...
                                          'dark_to_bright', 'bright_to_dark', ...
                                          'dark_to_bright', 'bright_to_dark', ...
                                          'bright_to_dark'};
                                                    % 每个边缘在 r 递增方向的灰度跳变

%% --- z 扫描 ---
cfg.z_nominal_mm                       = [-1.5, -1.0, -0.5, 0, 0.5, 1.0, 1.5];
                                                    % 标称 z 扫描点 (mm), 单调递增且含 0
cfg.N_frame                            = 10;        % 每 z 点采集帧数
cfg.N_round                            = 1;         % 重复轮数 (v0.1 = 1)
cfg.N_frame_min                        = 3;         % per_zpoint 最少有效帧数
cfg.N_z_min                            = 5;         % per_feature_round 最少有效 z 点数

%% --- 仿真 ---
cfg.sim_oversample                     = 10;        % 仿真过采样倍率 (无量纲)
cfg.sim_sub_pix_um                     = cfg.p_um_per_pix / cfg.sim_oversample;
                                                    % 子像素物理尺寸 (μm)
cfg.sim_default_window_pix             = 512;       % 默认仿真窗口大小 (pix)
cfg.sim_default_bg_DN                  = 2500;      % 默认背景 DN
cfg.sim_default_sigma_noise_DN         = 20;        % 默认高斯等效噪声 std (DN)
cfg.sim_default_seed                   = uint32(20260519);
                                                    % 默认仿真随机种子

% PSF 模型参数 (v0.1.1, 见背景文档第 7 章)
cfg.psf_airy_sigma_factor              = 0.42;      % Airy → Gaussian 经验系数:
                                                    %   sigma_airy = factor × r_Airy
                                                    %   v0.1 默认 0.42 (峰值匹配),
                                                    %   1/e^2 匹配可用 0.45.
                                                    %   非严格二阶矩, 是工程近似.
cfg.psf_geom_disk_to_sigma_factor      = 0.5;       % 几何离焦圆盘 second-moment
                                                    % equivalent Gaussian 单轴 σ:
                                                    %   sigma_geo = R_geo × factor
                                                    %   factor = 0.5 来自 uniform disk
                                                    %   单轴二阶矩 R^2/4 → σ = R/2

%% --- 拟合 ---
cfg.fit_window_pix                     = 512;       % 拟合窗口大小 (pix), 奇偶不强制
cfg.fit_bg_order                       = 1;         % 背景拟合阶数 (1 = 双线性平面)
cfg.fit_bg_residual_upgrade_DN         = 50;        % 背景残差升阶阈值 (DN)
cfg.fit_huber_c_factor                 = 1.345;     % Huber 拐点 (无量纲)
cfg.fit_huber_max_iter                 = 50;        % Huber IRLS 最大迭代
cfg.fit_huber_tol                      = 1e-6;      % Huber 收敛容差
cfg.fit_lsqnonlin_max_iter             = 200;       % lsqnonlin 最大迭代
cfg.fit_lsqnonlin_tol_x                = 1e-8;      % lsqnonlin 参数容差
cfg.fit_lsqnonlin_tol_fun              = 1e-8;      % lsqnonlin 函数容差
cfg.fit_edge_num_angles                = 720;       % 径向边缘采样角度数
cfg.fit_edge_search_half_width_pix     = 5;         % 边缘搜索半窗口 (pix)
cfg.fit_edge_parabola_half_width_pix   = 1;         % 抛物线亚像素拟合半窗口 (pix)
cfg.fit_min_rings_required             = 4;         % 最少需要检出的圆环数
cfg.fit_min_bg_points                  = 1000;      % 背景拟合最少点数

% --- Tier-2 fallback: R7-only fit (scale 固定为标定值) ---
% 触发条件: Tier-1 (7 环) 因 too_few_rings 失败 且 z_mm 已传入.
% 阈值/搜索窗按 σ_PSF 自适应缩放 (sigma_in_focus_pix / sigma_psf_pix).
cfg.fit_outer_only_enabled             = true;      % 启用 Tier-2 兜底
cfg.fit_outer_only_min_n_pts           = 200;       % Tier-2 最少 R7 点数 (满 720)
cfg.fit_outer_only_qc_rms_factor       = 3.0;       % Tier-2 rms 上限放宽倍数
cfg.fit_outer_only_qc_sigma_factor     = 5.0;       % Tier-2 σ_center 上限放宽倍数

% --- 拟合侧实现细节 ---
cfg.fit_edge_radial_step_pix           = 0.5;   % 径向 profile 采样步长 (pix)
cfg.fit_edge_min_grad_DN               = 100;   % 梯度峰检测最小绝对强度 (DN/pix)

% R5/R6 paired-edge (v0.1.1, 见背景文档第 9 章)
cfg.fit_paired_indices                 = [5, 6];    % 配对边索引
cfg.fit_paired_min_gap_pix             = 1.0;       % paired_resolved 最小间距 (pix)
cfg.fit_paired_max_gap_pix             = 2.5;       % paired_resolved 最大间距 (pix)
cfg.fit_paired_weight_factor           = 0.7;       % paired_resolved 权重折减

%% --- background mask ---
cfg.feature_mask_margin_pix            = 60;        % feature mask 外扩边距 (pix), v0.1 固定

%% --- QC ---
cfg.qc_boundary_margin_pix             = 20;        % 单帧中心距图像边缘最小距离 (pix)
cfg.qc_saturation_DN                   = 4000;      % 饱和阈值 (DN), 接近 12-bit max 4095
cfg.qc_rms_fit_max_pix                 = 0.3;       % 单帧半径残差 RMS 上限 (pix)
cfg.qc_sigma_center_max_pix            = 0.1;       % 单帧 σ_center 上限 (pix)

%% --- 集成层 ---
cfg.three_sigma_trim_factor            = 3.0;       % 3σ 剔除因子 (基于 MAD)
cfg.autocorr_min_N                     = 5;         % N_eff 估计最少样本
cfg.autocorr_rho_gate                  = 0.2;       % |rho1| < gate 时 N_eff = N
cfg.sigma_center_mean_gate_pix         = 0.02;      % algorithm gate, 不是 hard QC
cfg.sigma_mean_combine_str             = 'max';     % 'max'|'rss'|'repeat_only'|'fit_only'
                                                    % v0.1 默认 max (保守)
cfg.sigma_floor_pix                    = 1e-4;      % sigma 下限 (pix), 防 WLS 零除
cfg.rms_resid_gate_pix                 = 0.10;      % 线性拟合残差 RMS 阈 (pix)
cfg.max_resid_gate_pix                 = 0.30;      % 线性拟合残差 max 阈 (pix)

% WLS
cfg.fit_qr_rcond_min                   = 1e-12;     % R 矩阵 rcond 下限
cfg.chi2_red_warning_threshold         = 5.0;       % chi2_red 警告阈值

%% --- 不确定度 ---
cfg.theta_zero_floor_mrad              = 1e-3;      % theta_raw 近零时切换保守合成 (mrad)
cfg.u_stage_residual_x_mrad            = 0.0;       % stage 标定残差不确定度 x (mrad)
cfg.u_stage_residual_y_mrad            = 0.0;       % stage 标定残差不确定度 y (mrad)
cfg.stage_runout_mode_str              = 'included_in_apparent';
                                                    % v0.1 唯一模式: stage 真值进入 apparent

%% --- 产品规范 ---
cfg.theta_spec_mrad                    = 0.20;      % 远心度规格 (mrad)
cfg.U_raw_target_k2_mrad               = 0.05;      % 不确定度目标 k=2 (mrad)

%% --- 输出路径 ---
cfg.output_dir_base                    = 'output';
cfg.test_output_dir_base               = 'output/test_artifacts';

%% --- 通用 ---
cfg.run_seed                           = uint32(20260519);
                                                    % 端到端 demo 主种子

end
