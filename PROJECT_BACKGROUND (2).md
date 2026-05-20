# LS 远心度测试 - 项目背景 (三任务共享) v0.1.1

**版本**: v0.1.1, 2026-05-19
**用途**: 仿真侧 / 拟合侧 / 集成侧三个 AI 开发任务的共享背景文档

**v0.1.1 主要变更** (相对 v0.1):
- 补齐所有被三方 prompt 使用的 cfg 字段
- PSF 改为 second-moment equivalent Gaussian (几何项), Airy 项标记为经验拟合
- R5/R6 paired-edge 必须实现, paired_unresolved 不参与拟合
- sigma_u_mean 输出 4 项 (repeat/fit/gate/wls), 默认 used = max
- WLS 禁 inv, 用 QR 分解 + external scatter scaling
- stage runout 命名规范化, 真值与不确定度分开
- 所有 demo/test 显式 mkdir, 输出路径参数化
- struct 必须含 zone_id/feature_id/round_id/test_mode_str 分组字段

---

## 1. 项目目标 (1 句话)

测一个 LS 双远心镜筒的远心度是否 ≤ 0.20 mrad. 一人开发, 4 周内出结论. 本周做 A2 拟合 + 局部图像仿真.

---

## 2. 硬件与靶标

**镜头**: LS 双远心镜筒, |M| = 1, M = -1 (倒像), NA_obj = NA_img = 0.068, λ = 625 nm

**相机**: GMAX0505, 5120×5120, pixel pitch 2.5 μm, 12-bit mono

**靶标**: LBTEK RTS3Ee-P, 反色 (亮场+暗特征), 图案中心间距 1 mm

**A2 几何** (本周开发对象):

中心是 R₇ = 250 μm 的大黑实心圆 (遮光), 内部嵌套 3 圈透光细环带. 共 7 个明暗跳变边缘 (E1–E7), 7 圆同心.

```
半径 R (μm):    15.6   31.3   62.5   70.3   117.2   121.1   250
边缘编号:        E1     E2     E3     E4     E5      E6      E7
意义:
  r < 15.6:           黑 (中心遮光)
  15.6 < r < 31.3:    白 (透光环带 1)
  31.3 < r < 62.5:    黑
  62.5 < r < 70.3:    白 (透光环带 2)
  70.3 < r < 117.2:   黑
  117.2 < r < 121.1:  白 (透光环带 3)
  121.1 < r < 250:    黑
  r > 250:            白 (背景透光)

边缘方向 (递增 r 上的灰度跳变):
  E1: 黑→白    E5: 黑→白
  E2: 白→黑    E6: 白→黑
  E3: 黑→白    E7: 白→黑
  E4: 白→黑

边缘间距 (pix, p=2.5 μm/pix, |M|=1):
  E1-E2: 6.28 pix
  E2-E3: 12.5 pix
  E3-E4: 3.12 pix
  E4-E5: 18.8 pix
  E5-E6: 1.56 pix      ← 关键风险点
  E6-E7: 51.6 pix
```

E5/E6 间距 1.56 pix 是关键风险. v0.1 paired-edge 处理见第 9 章.

---

## 3. 坐标与符号约定

- u = 列号 (X 方向, 向右为正)
- v = 行号 (Y 方向, 向下为正)
- 左上角像素中心 (u, v) = (1, 1)
- 像方坐标 X_img_mm = M × X_obj_mm

**远心度公式** (集成侧用):
- object-side: θ_x_obj_mrad = (p / M) × k_x_pix_per_mm
- image-side:  θ_x_img_mrad = p × k_x_pix_per_mm

**stage runout 命名约定** (v0.1.1):

| 概念 | 变量名 | 单位 | 角色 |
|---|---|---|---|
| 仿真注入的真实 stage 漂移 | truth.stage_apparent_x_mrad | mrad | 进入 apparent θ, **不扣除** |
|  | truth.stage_apparent_y_mrad | mrad |  |
| stage 标定残差不确定度 | cfg.u_stage_residual_x_mrad | mrad | 进入 U_raw_k2 预算 |
|  | cfg.u_stage_residual_y_mrad | mrad |  |
| 模式标志 | cfg.stage_runout_mode_str | char | 'included_in_apparent' (v0.1 唯一) |

注意: 1 μm/mm = 1 mrad. 全部用 mrad 表示, 避免单位混淆.

本周 A2 拟合只关心**单帧中心 (u_c, v_c)**, 不涉及上述远心度公式.

---

## 4. 本周三任务分工

**仿真侧** (simulate_A2_patch 等): 生成带噪 12-bit 局部 A2 图像 (含 PSF 离焦、背景倾斜、噪声、子像素中心偏移), 输出真值.

**拟合侧** (fit_A2_center, fit_background_plane, huber_irls): 从 12-bit 图像反推 A2 同心圆中心, 输出 (u_c_pix, v_c_pix) 和不确定度.

**集成侧** (per_zpoint, per_feature_round, compute_uncertainty_raw, global_synth): 组装多帧/多 z/多轮结果, 跑端到端验证.

---

## 5. 接口契约 (三任务共享, 必须遵守)

### 5.1 仿真→拟合 接口

```matlab
patch = simulate_A2_patch(params, cfg)

% 输入 params (struct):
%   params.u_true_pix              double, 真中心 u (子像素, 局部坐标)
%   params.v_true_pix              double, 真中心 v
%   params.z_defocus_mm            double, 离焦量 (用于 PSF), 0 = 在焦
%   params.bg_DN                   double, 平均背景 DN (典型 2000–3000)
%   params.bg_tilt_u_DN_per_pix    double, 背景沿 u 方向梯度
%   params.bg_tilt_v_DN_per_pix    double, 背景沿 v 方向梯度
%   params.sigma_noise_DN          double, 等效高斯噪声 std
%   params.window_size_pix         double, 输出图大小 (奇数, 默认 cfg.fit_window_pix)
%   params.seed                    uint32, 随机种子

% 输出 patch (struct):
%   patch.I_DN                     uint16 [N x N], 12-bit 仿真灰度图 (0–4095)
%   patch.u_true_pix               double, 真中心 (回传 params)
%   patch.v_true_pix               double
%   patch.params_snapshot          struct, 输入参数副本
%   patch.window_size_pix          double
%   patch.window_origin_u_pix      double, 窗口左上角全局 u (本周 = 0 即可)
%   patch.window_origin_v_pix      double
%   patch.psf_sigma_used_pix       double, 实际使用的 PSF σ (用于调试/审计)
```

### 5.2 拟合→集成 接口

```matlab
result = fit_A2_center(I_DN, u_init_pix, v_init_pix, cfg)

% 输入:
%   I_DN                          uint16 [N x N], 局部 12-bit 图
%   u_init_pix                    double, 初值中心 u (局部坐标, 1-based)
%   v_init_pix                    double, 初值中心 v
%   cfg                           struct, 见第 6 章

% 输出 result (struct):
%   result.u_c_pix                double, 拟合中心 u (局部坐标)
%   result.v_c_pix                double
%   result.sigma_center_u_pix     double, 中心 u 标准不确定度
%   result.sigma_center_v_pix     double
%   result.scale_pix_per_um       double
%   result.rms_fit_pix            double, 半径残差 RMS
%   result.n_edge_points          int,    实际参与拟合的边缘点数
%   result.n_rings_detected       int,    实际检测到的圆环数 (≤7)
%   result.n_rings_paired_unresolved int, R5/R6 中 paired_unresolved 的环数 (0/1/2)
%   result.qc_pass                logical
%   result.qc_reason              char,
%   result.diagnostics            struct, 中间数据 (debug 用, 可选)
```

### 5.3 集成侧结果 struct 分组字段 (必须含)

所有 frame_result, zpoint_result, feature_round_result, summary 都必须含:

```matlab
.zone_id_str       char,    'T3' (v0.1 唯一)
.feature_id        int,     1 (本周单 feature)
.round_id          int,     1 (v0.1 N_round = 1)
.test_mode_str     char,    'object' | 'image'
```

否则 global_synth 无法分组.

---

## 6. 共享 cfg (v0.1.1 完整字段)

```matlab
% =========================================
%  cfg_default.m (v0.1.1)
% =========================================
%  所有字段都被三方 prompt 使用, 不可省略.
%  validate_cfg.m 必须检查每个字段存在性.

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
% 第 7 个边缘 (r > 250 进入背景) 是 黑→白, 但为了与 backgroud 一致约定为 bright_to_dark 也可,
% 实现时根据 S = B - I 后的梯度方向定义即可, 这里仅作文档参考.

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

% PSF 模型参数 (v0.1.1, 见第 7 章)
cfg.psf_airy_sigma_factor              = 0.42;   % 经验 Gaussian 等效系数
                                                  % σ_Airy ≈ factor × r_Airy
                                                  % 匹配准则: 峰值匹配 (factor ≈ 0.42)
                                                  % 或 1/e² 半径匹配 (factor ≈ 0.45)
                                                  % v0.1 用 0.42, v0.2 可调.
                                                  % 注意: 这不是严格 Airy 二阶矩,
                                                  %       是工程近似.

cfg.psf_geom_disk_to_sigma_factor      = 0.5;    % 几何离焦圆盘 second-moment
                                                  % equivalent Gaussian 单轴 σ:
                                                  % σ_geo = R_geo × factor
                                                  % factor = 0.5 来自 uniform disk
                                                  % 单轴二阶矩 σ_axis² = R²/4 → σ = R/2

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

% R5/R6 paired-edge 处理 (v0.1.1, 见第 9 章)
cfg.fit_paired_indices                 = [5, 6];   % R5, R6 配对
cfg.fit_paired_min_gap_pix             = 1.0;
cfg.fit_paired_max_gap_pix             = 2.5;
cfg.fit_paired_weight_factor           = 0.7;       % paired_resolved 时权重折减

%% --- background mask ---
cfg.feature_mask_margin_pix            = 60;       % v0.1: 固定保守值, 覆盖 z=±1.5 mm 最坏 PSF
% 注: v0.2 可升级 cfg.feature_mask_margin_mode_str = 'fixed' | 'auto_from_edge_width'

%% --- QC ---
cfg.qc_boundary_margin_pix             = 20;
cfg.qc_saturation_DN                   = 4000;
cfg.qc_rms_fit_max_pix                 = 0.3;
cfg.qc_sigma_center_max_pix            = 0.1;       % 单帧 σ

%% --- 集成层 ---
cfg.three_sigma_trim_factor            = 3.0;
cfg.autocorr_min_N                     = 5;
cfg.autocorr_rho_gate                  = 0.2;
cfg.sigma_center_mean_gate_pix         = 0.02;       % algorithm gate, 不是 hard QC
cfg.sigma_mean_combine_str             = 'max';      % 默认 (v0.1)
                                                      % 可选: 'max'|'rss'|'repeat_only'|'fit_only'
cfg.sigma_floor_pix                    = 1e-4;       % σ 下限, 防 WLS 零除
cfg.rms_resid_gate_pix                 = 0.10;
cfg.max_resid_gate_pix                 = 0.30;

% WLS
cfg.fit_qr_rcond_min                   = 1e-12;
cfg.chi2_red_warning_threshold         = 5.0;

%% --- 不确定度 ---
cfg.theta_zero_floor_mrad              = 1e-3;       % theta_raw 接近 0 时切换保守合成
cfg.u_stage_residual_x_mrad            = 0.0;        % stage 标定残差不确定度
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
```

---

## 7. PSF 模型 (v0.1.1)

```matlab
% v0.1 PSF 仿真: 几何离焦 + Airy 衍射, 简化高斯合成
%
% 几何离焦圆盘: 物方半径 R_geo_um = NA_obj × |z_mm| × 1000
%   uniform disk 单轴二阶矩 → equivalent Gaussian 单轴 σ:
%     sigma_geo_um = R_geo_um × cfg.psf_geom_disk_to_sigma_factor    (默认 0.5)
%
% Airy 衍射: 一阶环半径 r_Airy_um = 0.61 × λ / NA_img
%   工程近似 Gaussian: sigma_airy_um = r_Airy_um × cfg.psf_airy_sigma_factor
%   注意: cfg.psf_airy_sigma_factor 是经验拟合系数, 不是严格二阶矩.
%        v0.1 默认 0.42, 对应"峰值匹配"准则.
%        若需要其他匹配准则 (1/e² 半径, FWHM 等), 可调整该 cfg 值.
%
% 合成 (假设两源近似独立 Gaussian):
%   sigma_PSF_um = sqrt(sigma_geo_um² + sigma_airy_um²)
%   sigma_PSF_sub_pix = sigma_PSF_um / cfg.sim_sub_pix_um
%
% 卷积:
%   I_canvas_blurred = imgaussfilt(I_canvas, sigma_PSF_sub_pix)
%
% 范围风险 (NA=0.068, λ=0.625, p=2.5):
%   z=0:    sigma_PSF ≈ 0.95 μm = 0.38 pix     (Airy dominate)
%   z=0.5:  sigma_PSF ≈ 17.0 μm = 6.8 pix
%   z=1.5:  sigma_PSF ≈ 51.0 μm = 20.4 pix    (E5/E6 必粘连)
%
% v0.1 PSF 是算法压力测试近似, 不是物理光学严格 PSF.
% 真实双远心镜头离焦 PSF 含像差、光阑形状、相干衍射, 与本近似差距未知.
% v0.2 可升级为完整 Airy disk × geometric disk 卷积或实测 PSF.
```

---

## 8. sigma_u_mean 四类输出 (v0.1.1)

集成侧 per_zpoint 输出**四个**字段, 不混用:

| 字段 | 计算方法 | 用途 |
|---|---|---|
| sigma_u_mean_repeat_pix | std(u_kept) / √N_eff_u | 帧间重复性散布 |
| sigma_u_mean_fit_pix | √(mean(σ_center_u²_kept)) / √N_eff_u | 单帧拟合不确定度均值 |
| sigma_u_mean_gate_pix | max(repeat, fit) | algorithm gate 用, 保守上界 |
| sigma_u_mean_wls_pix | 按 cfg.sigma_mean_combine_str | per_feature_round WLS 权重用 |

`sigma_mean_combine_str` 默认 `'max'` (v0.1 保守). 可选: `'max'` | `'rss'` | `'repeat_only'` | `'fit_only'`.

**注意**: `max` 是 v0.1 工程保守策略, 不是严格不确定度合成. 严格合成方法 (考虑两项相关性) 走 v0.7.

`sigma_u_mean_gate_pix` 与 cfg.sigma_center_mean_gate_pix (0.02) 比较, 是 algorithm gate.

---

## 9. R5/R6 paired-edge 处理 (v0.1.1 简化版)

```
v0.1 实现 (拟合侧 extract_radial_edges):

对每个角度 θ_k 的径向 profile:

Step 1: 全局梯度峰检测
  在 r ∈ [0, R_7_pix + margin] 范围检测所有梯度极值 (含方向).

Step 2: 对 R1, R2, R3, R4, R7 (单峰边缘):
  在期望位置 ± fit_edge_search_half_width_pix 范围找最强匹配方向的峰.
  无峰 → 该边缘在该角度 missing.

Step 3: 对 R5/R6 paired:
  期望位置中点 = (R5_pix + R6_pix) / 2 ≈ 47.66 pix
  搜索半径 = fit_edge_search_half_width_pix + (R6-R5)/2 (适当扩大)
  
  检测该范围内匹配方向交替的峰对:
    Case A: 检到 ≥ 2 个峰, 方向交替, 距离 ∈ [fit_paired_min_gap_pix, fit_paired_max_gap_pix]:
      → paired_resolved
      → 较小 r 的峰赋给 R5 (黑→白), 较大 r 的峰赋给 R6 (白→黑)
      → 权重 = fit_paired_weight_factor (默认 0.7)
    
    Case B: 检到 1 个峰:
      → paired_unresolved
      → 两个边缘都不参与该角度的中心拟合
      → 禁止将该峰复用给 R5 或 R6 中任一个
    
    Case C: 检到 0 个峰:
      → 两边缘都 missing
    
    Case D: 检到多峰但方向不匹配或距离不合理:
      → paired_unresolved, 同 Case B

Step 4: 输出每个 edge 点附加字段:
  edges(k).paired_status_str ∈ {'single', 'paired_resolved', 'paired_unresolved', 'missing'}
  edges(k).paired_with_idx (仅 paired_resolved 时)

v0.1 不实现: 双 erf 局部模型拟合, BIC/F-test 单峰 vs 双峰判定.
v0.2 才加: cfg.fit_paired_split_method_str = 'simple' | 'double_erf_bic'
```

`fit_A2_center` 主拟合阶段:
- paired_unresolved 的边缘点**不参与**残差和拟合
- paired_resolved 的两点参与, 权重折减 `fit_paired_weight_factor`
- 输出 `result.n_rings_paired_unresolved` ∈ {0, 1, 2}, 表示 R5/R6 中有几个被标 unresolved

---

## 10. PSF 离焦分级验收 (v0.1.1)

PSF 模型在 z=±1.5 mm 下 σ_PSF ≈ 20 pix, R5/R6 间距 1.56 pix 必粘连. 因此**不能**对所有 z 强制相同精度要求.

| 级别 | 条件 | 中心精度目标 | 环检出目标 |
|---|---|---|---|
| V0 | z=0, 无噪声, 无 tilt | error < 0.005 pix | 7 环全检 |
| V1 | z=0, sigma_noise=20 DN, 默认 tilt | error < 0.02 pix | 7 环全检 |
| V2 | z=±0.5 mm, sigma_noise=20 DN | error < 0.03 pix | ≥ 6 环检出 |
| V3 | z=±1.5 mm, sigma_noise=20 DN | error < 0.10 pix, 不崩溃 | ≥ 4 环, allow R5/R6 paired_unresolved |

V3 允许 paired_unresolved 但拟合代码不能崩溃.

**项目级风险**: z=±1.5 mm 大离焦下 QC fail 可能高, 影响远心度斜率拟合质量. 是否缩小 z 范围由集成侧 z_range_sweep_demo 决定, 不在 v0.1 直接决策.

---

## 11. 硬性规则 (三任务都遵守)

1. 所有变量名带单位后缀: `_pix`, `_um`, `_mm`, `_mrad`, `_DN`
2. 所有阈值来自 cfg, 不在函数体内写数字 (魔法数禁止)
3. 显式 rng(seed)
4. 不使用 Statistics Toolbox, 不使用 `robustfit`, 不使用 `poissrnd`
5. 中文详细注释
6. 函数签名严格按第 5 章, 不增减字段
7. 12-bit 输出 uint16, 范围 0–4095
8. 坐标系 1-based, MATLAB 习惯
9. **禁止使用 `inv()` 求矩阵逆**. 用左除 `\`、QR、Cholesky.
10. **所有 demo 和 test 函数, 第一个参数都是 output_dir_base (可选, 有默认值)**, 函数开头必须显式 mkdir 子目录, 不依赖默认行为. 工具函数 `ensure_output_dir(base, sub)` 放在 `src/utils/`.
11. 集成侧所有结果 struct **必须含** zone_id_str / feature_id / round_id / test_mode_str
12. WLS 实现顺序: 先 NaN 删除 → 再 sigma floor → 再算 w_sqrt → QR → 检查 rcond → 解 beta → external scatter scaling.
13. 测试中**视觉检查必须改成数值断言** (assert). 不允许 "目视检查" 类描述.
14. R5/R6 paired-edge: 禁止一个峰复用给两个边缘 (v0.1).

---

## 12. 本周验收清单

**仿真侧**:
```
□ simulate_A2_patch 跑通, 输出 uint16 512×512 图
□ 数值断言: 径向 profile 上检出 7 个明暗跳变, 位置误差 < 0.5 pix
□ 子像素位移真值精确 (T2 数值断言)
□ 离焦 z=0/0.5/1.5 mm 三档 sigma_PSF 数值符合公式
□ 所有 demo/test 显式 ensure_output_dir
```

**拟合侧**:
```
□ huber_irls 单测通过 (5 个 case)
□ fit_background_plane 在合成图上残差 < 2 DN
□ fit_A2_center V0 (z=0, 无噪): 中心误差 < 0.005 pix
□ fit_A2_center V1 (z=0, sigma=20 DN): 中心误差 < 0.02 pix
□ fit_A2_center V2 (z=±0.5 mm): 中心误差 < 0.03 pix
□ fit_A2_center V3 (z=±1.5 mm): 不崩溃, n_rings_paired_unresolved 报告合理
□ R5/R6 paired-edge: 禁止一峰复用 (数值断言)
□ 不使用 inv()
```

**集成侧**:
```
□ cfg_default.m 字段完整, validate_cfg.m 缺字段立即 error
□ per_zpoint 输出 4 类 sigma_u_mean (repeat/fit/gate/wls)
□ per_feature_round 用 QR + external scatter scaling
□ 端到端 demo: 注入 θ_x_truth = 0.10 mrad, 仿真 7 z × 10 帧, 反算 |θ - 0.10| < 0.02 mrad
□ C0 (θ=0): sigma_u_mean_gate ≤ 0.02 pix, |θ_recovered| < 0.005 mrad
□ C4 (truth.stage_apparent_x_mrad=0.10): apparent θ ≈ 0.10 mrad, 未被自动扣除
□ z_range_sweep_demo 数据表字段定义完成 (即使本周不画完整图)
□ 所有 struct 含 zone_id_str/feature_id/round_id/test_mode_str
```

---

**冻结 v0.1.1**.
