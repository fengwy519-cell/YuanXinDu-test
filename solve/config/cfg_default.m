function cfg = cfg_default()
% cfg_default  返回 LS 远心度测试 v0.1.1 默认配置
%
% 用法:
%   cfg = cfg_default();
%
% 说明:
%   所有字段为远心度仿真+反算流水线共享配置 (历史背景见 docs/archive/CONTEXT.md).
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

%% --- A 类同心圆几何 (图纸已确认, LBTEK RTS3Ee-P) ---
% A1/A2/A3/A4 共享 7 边几何拓扑, 仅半径数值不同 (A1 最大, A4 最小, 比例 2:1:0.5:0.25).
% A2 字段保留为历史接口; A1/A3/A4 通过统一渲染层 render_concentric_circles 复用.
cfg.A1_R_um                            = [31.3, 62.5, 125, 140.6, 234.4, 242.2, 500];
                                                    % A1 7 边半径 (μm), 单调递增
cfg.A2_R_um                            = [15.6, 31.3, 62.5, 70.3, 117.2, 121.1, 250];
                                                    % A2 7 边半径 (μm), 单调递增 (主标定特征)
cfg.A3_R_um                            = [7.8, 15.6, 31.3, 35.2, 58.6, 60.5, 125];
                                                    % A3 7 边半径 (μm), 单调递增
cfg.A4_R_um                            = [3.9, 7.8, 15.6, 17.6, 29.3, 30.3, 62.5];
                                                    % A4 7 边半径 (μm), 单调递增 (最小特征)
cfg.A2_n_edges                         = 7;         % 同心圆边缘数 (A1/A2/A3/A4 共享)
cfg.A2_edge_polarity_str               = {'dark_to_bright', 'bright_to_dark', ...
                                          'dark_to_bright', 'bright_to_dark', ...
                                          'dark_to_bright', 'bright_to_dark', ...
                                          'bright_to_dark'};
                                                    % 每个边缘在 r 递增方向的灰度跳变 (各 A 共享)

%% --- B 类十字线几何 (LBTEK RTS3Ee-P) ---
% 五种十字线图案, 全部长度 = 500 μm. B3 为单线, 其余为双线.
% 双线"两线间空隙"默认 = 2 × 线宽 (待图纸最终确认; 可在 cfg 中独立调整).
cfg.B_length_um                        = 500;       % 十字线全长 (μm), 5 个图案共享
cfg.B_linewidth_um                     = struct( ...
    'B1', 6.25, ...                                 % 双线, 线宽 6.25 μm
    'B2', 12.5, ...                                 % 双线, 线宽 12.5 μm
    'B3', 50.0, ...                                 % 单线, 线宽 50   μm
    'B4', 25.0, ...                                 % 双线, 线宽 25   μm
    'B5', 100.0);                                   % 双线, 线宽 100  μm
cfg.B_is_double                        = struct( ...
    'B1', true,  ...
    'B2', true,  ...
    'B3', false, ...
    'B4', true,  ...
    'B5', true);
cfg.B_doubleline_gap_factor            = 2.0;       % gap = factor × linewidth (默认 2)
                                                    % 两线"中心间距" = (linewidth + gap)
                                                    %                = linewidth × (1 + factor)

%% --- 九宫格布局 (用于串扰仿真) ---
% 单元中心间距 1 mm, 3×3 排列 (按图纸): 第 1 排 A1 B1 A2, 第 2 排 B2 B3 B4, 第 3 排 A3 B5 A4.
% 坐标约定: B3 位于网格中心 (offset = 0,0).
cfg.grid_pitch_um                      = 1000;      % 相邻图案中心间距 (μm)
cfg.grid_layout_3x3                    = {'A1', 'B1', 'A2'; ...
                                          'B2', 'B3', 'B4'; ...
                                          'A3', 'B5', 'A4'};
                                                    % 行 = v 方向 (上→下), 列 = u 方向 (左→右)

%% --- 串扰扫描 ---
cfg.crosstalk_bias_threshold_factor    = 3.0;       % bias 超 factor × qc_sigma_center_max_pix
                                                    % 时记录 z_crosstalk_threshold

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
cfg.fit_outer_only_min_n_pts           = 100;       % Tier-2 最少 R7 点数 (满 720)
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
cfg.truth_consistency_tol_pix          = 1e-6;      % Task 1: per_zpoint 内同一 z 各帧 truth std
                                                    % 大于此值时 truth_consistency_warning=true
                                                    % (仿真器一般完全确定, std 应=0; 留容差防浮点噪声)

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

%% --- Pipeline 模式开关 (Task 0) ---
% 这些开关给后续 template estimator / acceptance / 报告口径预留接入点,
% 默认值保持 legacy 行为完全不变 — 不调用模板算法、不改 WLS、不改报告结构.
cfg.estimator_mode                     = 'legacy';
                                                    % 'legacy'           : 旧 edge-based 算法
                                                    % 'template_shadow'  : 模板算法并行输出 diagnostics, 不替代主结果
                                                    % 'template_primary' : 白名单 pattern 用模板结果替代主结果
cfg.template_uncertainty_mode          = 'stub';
                                                    % 'stub' : LUT 未建立时用 cfg 默认值返回 NaN/常量
                                                    % 'lut'  : 从 template_uncertainty_lut.mat 读取 kappa / sigma_model

% --- Task 4B: template sigma_used 公式 cfg 默认值 ---
% sigma_used_u = max(kappa_u * sigma_fit_u, sigma_mc_floor_u, sigma_model_u, sigma_floor)
% Task 4B 阶段 LUT 为空 (mode='stub'), 全部按这些默认值返回. Task 5 nominal MC
% 后会得到 per-(pattern, z) 的 kappa / sigma_mc_floor; Task 6 stress 后会得到
% per-(pattern, z) 的 sigma_model. 在那之前用这些保守默认值.
cfg.template_default_kappa             = 1.0;       % 信息矩阵 inflation factor 默认 (无放大)
cfg.template_default_sigma_mc_floor_pix = 0.01;     % Monte Carlo 散布底 (pix), 估算下限
cfg.template_default_sigma_model_pix    = 0.05;     % 模型失配 bias 上限 (pix), 保守值
                                                    % sigma_floor 继承 cfg.sigma_floor_pix (WLS 用同一字段)

% --- Task 5C: template_uncertainty_lut.mat 路径 ---
% mode='lut' 时 lookup_template_uncertainty_lut 从此路径读 .mat. 文件不存在
% (e.g. MC 还没在本机跑过) 时 warn 一次然后 fallback 到 cfg 默认 (mode='stub' 行为).
% 默认 'solve/config/template_uncertainty_lut.mat' — 与 cfg_default.m 同目录, 不被
% .gitignore 排除, 用户在 MATLAB 本地跑完 MC 后 git add+commit+push 即生效.
cfg.template_uncertainty_lut_path      = 'solve/config/template_uncertainty_lut.mat';

cfg.report_mode                        = 'simulation';
                                                    % 'simulation'  : 顶层显示 Algorithm QC, 有 truth/error/coverage
                                                    % 'measurement' : 顶层显示 Measurement Verdict, 无 truth
cfg.template_primary_patterns          = {};
                                                    % template_primary 模式下用模板结果替代 legacy 的白名单 pattern,
                                                    % 元素必须属于 {'A1'..'A4','B1'..'B5'}; 空 cell = 不替换任何 pattern

% --- 模板优化器 + 抗 pixel-locking 初值 (2026-06 诊断后接入) ---
% 诊断(SIMULATION_RESULTS §2.2/§2.3)证实:模板 pixel-locking 是 H2(优化器从整数像素
% 初值没迈到亚像素真极小),非 H1(真极小被渲染 ripple 推离)——真极小可复现,近真值初值
% 下两种 solver 都 gain≈1。故:
cfg.template_solver                    = 'lm';      % 模板中心优化器: 'lm'(手写 LM,稳健,
                                                    %   Octave 兼容,本问题优于 lsqnonlin) | 'lsqnonlin' | 'auto'
cfg.template_seed_from_legacy          = true;      % true: 模板初值播种到 legacy 质心(coarse→fine,
                                                    %   并跳过 NCC,避免把好的亚像素初值重定位回整数栅格)。
                                                    %   legacy qc 失败 / 越界时自动回退到 patch 中心 + NCC(旧行为)。
                                                    %   仅在 estimator_mode≠legacy 时生效 → legacy 路径 bit-exact 不变。
cfg.use_pattern_z_acceptance           = false;
                                                    % true  : WLS 之前查 pattern_z_acceptance 表, Reject 不进 WLS
                                                    % false : 全部 zres 直接进 WLS (legacy 行为)

% --- Task 7: pattern×z acceptance gate 策略 (use_pattern_z_acceptance=true 时由驱动消费) ---
% 透明的 cfg 驱动规则 (不依赖已退役的 LUT/coverage 机器; σ_model≈0, A4 已弃用):
%   Reject    : pattern ∈ acceptance_reject_patterns        → 该 (pattern,z) 不进 WLS
%   LowWeight : pattern ∈ acceptance_lowweight_patterns 且 |z|≥abs_z → σ_wls ×= 倍数 (降权)
%   Pass      : 其余, 正常进 WLS
cfg.acceptance_reject_patterns         = {'A4'};    % 最小特征/最噪, 项目决定弃用
cfg.acceptance_lowweight_patterns      = {};        % 默认空 (可填 {'A3','B1','B2'} 等小特征)
cfg.acceptance_lowweight_abs_z_mm      = 1.0;       % 超过此 |z| 才对上面 pattern 降权
cfg.lowweight_sigma_multiplier         = 3.0;       % LowWeight 时 σ_wls 放大倍数 (>1)

% --- Task 7: zero-telecentricity bias sweep QC 阈值 ---
% truth θ=0 时算法不应伪造斜率; |θ̂_x|,|θ̂_y| 任一超此阈值即 zero-slope QC fail。
cfg.zero_slope_qc_threshold_mrad       = 0.010;     % (参考) 伪斜率绝对量级提示, ≪ spec 0.20
cfg.zero_slope_qc_k_sigma              = 2;         % zero-slope QC 主判据: |θ̂|≤k·σ_θ (与零统计一致)

end
