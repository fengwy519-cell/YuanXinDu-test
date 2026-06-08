# 项目背景与现状 (CONTEXT)

> 本文件给接手开发者用. 读完应该理解：项目目的 / 硬件 / 数据流 / 当前算法 / 已知问题 / 改造方向 / 已完成与待完成工作.
> Task 路线图见 [HANDOFF.md](./HANDOFF.md). 操作 demo 见 [HOW_TO_USE.md](./HOW_TO_USE.md).

---

## 1. 项目目标

测一个 **LS 双远心镜筒**的远心度是否 ≤ **0.20 mrad**。仿真+反算工具集：

```
注入真实远心度 (θ_x, θ_y)  →  9 种 pattern 仿真灰度图 (含 PSF + 噪声)
                            →  算法识别每张图的质心
                            →  WLS 拟合质心随 z 的直线
                            →  反算斜率 → 比较 truth → verdict
```

实测时：每个 pattern 由调用方负责视场分割切出 ROI，算法不变。

---

## 2. 硬件与靶标

**镜头**: LS 双远心镜筒, |M| = 1, M = -1 (倒像), NA_obj = NA_img = 0.068, λ = 625 nm

**相机**: GMAX0505, 5120×5120, pixel pitch 2.5 μm, 12-bit mono

**靶标**: LBTEK RTS3Ee-P, 反色 (亮场 + 暗特征), 图案中心间距 1 mm

**9 个 pattern**（按九宫格排列, 中心是 B3）:

| 类 | 名称 | 几何 | 关键尺寸 |
|---|---|---|---|
| A | A1, A2, A3, A4 | 7 环同心圆 (4 暗 / 3 亮环带) | 比例 2:1:0.5:0.25 (A1 最大, A4 最小) |
| B | B1, B2, B4, B5 | 双线十字 | 线宽 6.25 / 12.5 / 25 / 100 μm |
| B | B3 | 单线十字 | 线宽 50 μm |

**A2 几何示例** (主标定 anchor):

```
半径 R (μm):  15.6  31.3  62.5  70.3  117.2  121.1  250
边缘:          E1    E2    E3    E4    E5     E6     E7
间距 (pix):       6.28  12.5  3.12  18.8  1.56  ←关键风险 51.6
```

E5/E6 间距 1.56 pix 是临界点：z=±1.5 mm 时 σ_PSF ≈ 20 pix，E5/E6 必粘连。详细 paired-edge 处理见 `extract_radial_edges.m`。

A1-A4 共享 7 环拓扑，仅半径数值不同，渲染走统一入口 `render_concentric_circles`。

---

## 3. 坐标与公式

- **u** = 列号 (X 方向, 向右为正)
- **v** = 行号 (Y 方向, 向下为正)
- 左上角像素中心 (u, v) = (1, 1), **1-based**
- 像方 X_img_mm = M × X_obj_mm

**远心度换算**:
- object-side: `θ_x_obj_mrad = (p_um_per_pix / M_dimless) × k_x_pix_per_mm`
- image-side:  `θ_x_img_mrad = p_um_per_pix × k_x_pix_per_mm`

(1 μm/mm ≡ 1 mrad, 全程用 mrad。)

**stage runout 命名约定** (严格区分, 勿混用):

| 概念 | 字段 | 角色 |
|---|---|---|
| 仿真注入的真实 stage 漂移 | `truth.stage_apparent_x/y_mrad` | 进入 apparent θ, **不扣除** |
| stage 标定残差不确定度 | `cfg.u_stage_residual_x/y_mrad` | 进入 U_raw_k2 预算 |
| 模式标志 | `cfg.stage_runout_mode_str` | `'included_in_apparent'` (v0.1 唯一) |

---

## 4. 数据流 (legacy 路径)

```
                       cfg_default ──┐
                                     ▼
truth (注入真值) ──► simulate_feature_patch ──► patch.I_DN (uint16, 12-bit)
                                              │
                                              ▼  attach_truth_snapshot + alias 三件套
                                       fit_feature_center
                                              │  (dispatch by feature_spec.type)
                                              ▼
                                  frame_result (含 u_c, v_c, σ, QC, has_truth, err_*, ...)
                                              │  × N_frame
                                              ▼
                                        per_zpoint
                                              │  四类 σ_mean + truth 聚合 + err_u_mean
                                              ▼
                                       per_feature_round
                                              │  WLS + theta_truth (via fit_truth_slope_equal_weight)
                                              ▼  WLS 数学不变, U_centroid 已计算
                                       global_synth
                                              │
                                              ▼
                              combine_object_image_verdict
                                              │
                                              ▼
                                   res.verdict_str + summary.json + report_ch.md
```

---

## 5. 当前算法路径 (legacy, 已实现)

| 阶段 | 入口 | A 类做法 | B 类做法 |
|---|---|---|---|
| 单帧 fit | `fit_feature_center` → 分派 | `fit_concentric_center` 7 环径向梯度 + lsqnonlin | `fit_crosshair_center` 投影 + 边缘对 |
| 单 z 聚合 | `per_zpoint` | 3σ trim + lag-1 N_eff + 4 类 σ_mean (repeat/fit/gate/wls) | 同 |
| 多 z 拟合 | `per_feature_round` | WLS (QR + chi2_red 外尺度) → θ_x/y_raw | 同 |
| 不确定度 | `compute_uncertainty_raw` | 3 项 RSS + k=2 扩展 | 同 |
| 最终判定 | `combine_object_image_verdict` | (theta + U_k2) ≤ θ_spec ? PASS : FAIL | 同 |

**当前主要缺陷**:

1. **A3/A4/B 类大离焦失败**: PSF σ 在 z=±1.5 mm 时达 20 pix，远超 A3/A4 的最小环间距和 B 类细线宽度，边缘检测必然崩溃。
2. **不确定度可能低估**: σ_fit (Jacobian 协方差) 没有 model-mismatch / coverage inflation，仅在仿真模型完美匹配时才可信。
3. **零远心度伪斜率风险**: 算法 bias 可能伪造成远心度，没有 zero-slope sweep 检测。

---

## 6. 改造方向 (PSF-aware Template + Uncertainty Calibration)

诊断：大尺度 PSF 把高频边缘抹平，但**整体灰度分布仍含中心信息**。

策略：

```
PSF-aware template forward model fitting
+ offline uncertainty calibration (kappa, sigma_mc_floor, sigma_model)
+ pattern × z acceptance LUT
+ conservative sigma_used propagation
+ simulation algorithm QC vs measurement final verdict (语义分离)
```

完整路线图见 [HANDOFF.md](./HANDOFF.md)。**重要：仿真阶段的 PASS/FAIL 是"算法 QC"，不是"测量最终 verdict"**。

---

## 7. 当前完成情况

| 阶段 | 状态 | 关键 commit |
|---|---|---|
| **Task 0**: cfg 模式开关 (`estimator_mode/report_mode/...`) + 二次校验 | ✅ | `6693d30` |
| **Task 1A**: 单帧 truth 注入 + fit/QC alias 三件套 | ✅ | `972bfba`, `b13c46a` |
| **Task 1B**: per_zpoint / per_feature_round truth 聚合 + `fit_truth_slope_equal_weight` | ✅ | `e48c932`, `3680b33`, `10bb72e` |
| **Task 1C**: `summary.json` + 报告口径调整 | ✅ | `cf719b8` |
| **Task 1D**: 中文 `summary_ch.json` + `report_ch.md` (含 per-z 表/图表说明/未实现字段清单) | ✅ | `80d03fc`, `aa682e5` |
| **Task 2**: 模板渲染 + PSF 卷积 + NCC 粗定位 (shadow 基础设施) | ✅ | `a7a658f`, `3bab469` |
| **Task 3 (骨架)**: template centroid fit — variable projection + QR + LM (无 OT 兜底), 单元测试 10 sub-test | ✅ | `91a27ba` |
| **Task 3 (shadow 接入)**: `cfg.estimator_mode='template_shadow'` 把 template fit 输出塞进 `fr.diagnostics.template`, legacy 主结果 bit-exact 不变. `template_primary` 模式 Task 3 阶段仍同 shadow (主结果不替换, 留 Task 4C) | ✅ | `bd3c3e0` |
| **Task 4A (协方差)**: Schur complement + 解析/FD Jacobian + 2×2 协方差 + 病态检测; `fit_template_center` 输出 `sigma_center_*_pix` + diagnostics; 单元测试 7 sub-test | ✅ | `efbd3b0` |
| **Task 4B (sigma_used)**: `lookup_template_uncertainty_lut` stub + `compute_sigma_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)` + cfg 3 新字段 + validator 3 新校验; `fit_template_center` 输出 `sigma_used_*_pix` + `uncertainty` 分量诊断; 单元测试 8 sub-test | ✅ | `7113e6d` |
| **Task 4C**: `template_primary` 模式下按 `cfg.template_primary_patterns` 白名单替换 `fr.u_c_pix / v_c_pix / sigma_center_* / qc_*` 为 template 输出; `err_*` 等 alias 自动重算; `legacy_backup` 存 `fr.diagnostics.template`; 非白名单 / template 失败 / 低观测度 σ 均不替换; 测试 T5 替换 + T8 非白名单 bit-exact + T9/T10 helper gate | ✅ | (本轮 commit) |
| **Task 5**: Nominal Monte Carlo + coverage calibration | ⏳ | - |
| **Task 6**: Stress sim + sigma_model + pattern/z acceptance | ⏳ | - |
| **Task 7**: 受控 WLS 接入 + zero-slope sweep + 报告完善 | ⏳ | - |

**Task 0–4 不破坏任何 legacy 算法行为**。默认 `cfg.estimator_mode='legacy'` 下数值结果与改造前**完全一致 (bit-exact)**, 由 `test_run_pattern_template_shadow` 守护. Task 3 shadow / Task 4C primary 非白名单模式仅在 `fr.diagnostics.template` 新增子字段, 不动主结果. Task 4C primary + 白名单命中模式按设计**主动改写** `fr.u_c_pix / v_c_pix / sigma_center_* / qc_*` 为 template 输出.

---

## 8. 关键架构原则 (开发必读)

### 8.1 legacy 默认不破坏

所有新功能由 `cfg.estimator_mode / report_mode / use_pattern_z_acceptance / ...` 控制。**默认值必须保持 legacy 行为不变**。`validate_pipeline_config.m` 强制校验配置合法性。

### 8.2 alias-only 字段策略

新增字段时**不重命名**旧字段，只添加别名 / 派生字段：

| 旧字段 | 新别名 | 关系 |
|---|---|---|
| `u_c_pix` | `u_fit_pix` | 同值 |
| `sigma_center_u_pix` | `sigma_used_u_pix` | Task 1 = 同值, Task 4+ 升级为 `max(κσ_fit, σ_mc_floor, σ_model, σ_floor)` |
| `qc_pass` | `algorithm_qc_pass` | Task 1 同值, Task 5/6 升级语义 |
| `theta_x_raw_mrad` | `theta_x_fit_mrad` | 同值 |

旧测试零侵入。

### 8.3 inverse-crime 防护

模板渲染（`render_template_patch`, aa_factor=4 + conv2）与仿真器（`simulate_feature_patch`, oversample=10 + imgaussfilt）**故意走不同路径**。Task 5/6 还要进一步加入 PSF 失配 / 几何扰动让"生成模型 ≠ 拟合模型"。

### 8.4 struct array 字段一致性

`per_zpoint` 输入 N×1 frame_results 数组、`run_pattern_telecentricity` 内 `[accum, frame_results]` 横向 concat。任何代码路径（成功/失败/兜底）**必须返回同一组字段**，否则 MATLAB struct array 概念崩溃。
- `fill_zres_defaults` / `fill_fres_defaults` 必须填满所有字段。
- QC fail 路径必须同步 `algorithm_qc_pass/reason` 与 `qc_pass/qc_reason`。

### 8.5 isfield 兜底

`per_zpoint` / `per_feature_round` 可能被测试代码或下游模块用手工构造的 struct 调用，**不能假设新字段存在**。一律 `if isfield(s, 'has_truth') && s.has_truth ...`，缺字段时静默走"无 truth" 路径。

### 8.6 硬性规则（继承自 v0.1.1, 仍在）

1. 所有变量名带单位后缀：`_pix`, `_um`, `_mm`, `_mrad`, `_DN`
2. 所有阈值来自 `cfg`, 函数体内**禁止魔法数**
3. 显式 `rng(seed)`
4. 不使用 Statistics / Signal Processing Toolbox（已自实现 / 走 `octave_compat/`）
5. 函数签名严格按现有契约
6. 12-bit 输出 uint16, 范围 0–4095
7. 坐标系 1-based, MATLAB 习惯
8. **禁止使用 `inv()`**, 用左除 `\` / QR / Cholesky
9. 所有 demo/test 第一参数是 `output_dir_base`, 显式 `ensure_output_dir`
10. 集成 struct **必须含** `zone_id_str / feature_id / round_id / test_mode_str`
11. WLS 顺序：NaN 删除 → sigma floor → w_sqrt → QR → rcond 检查 → 解 beta → external scatter scaling
12. 测试用 `assert`, 不允许"目视检查"
13. R5/R6 paired-edge：禁止一峰复用给两个边缘

静态检查脚本 `test_no_inv_usage` 守护规则 #8。

---

## 9. 关键配置开关

```matlab
cfg.estimator_mode             % 'legacy' | 'template_shadow' | 'template_primary'
cfg.template_uncertainty_mode  % 'stub' | 'lut'
cfg.report_mode                % 'simulation' | 'measurement'
cfg.template_primary_patterns  % cell, 哪些 pattern 用模板算法替代 legacy (默认 {})
cfg.use_pattern_z_acceptance   % logical, 是否启用 pattern × z acceptance gate
cfg.truth_consistency_tol_pix  % per_zpoint truth std warning 阈值
```

**默认值在 `cfg_default.m`，且必须保持 legacy 等价行为**。

---

## 10. 文件结构概览

> **2026-06 重组后结构**(权威说明见 [README](./README.md) 与 [solve/README.md](./solve/README.md))。

```
test/
├── solve/                       ★ 解算核心 (可独立打包; 不依赖 simulate/reliability)
│   ├── config/                       cfg_default(阈值唯一来源) + validate_cfg/validate_pipeline_config
│   ├── geometry/                     build_feature_spec(靶标几何) + compute_psf_sigma(PSF,偶对称) + compute_feature_window_pix
│   ├── single_frame/                 单帧质心拟合:
│   │   ├── fit_feature_center.m            分派入口 (A→concentric, B→crosshair)
│   │   ├── fit_concentric_center / fit_crosshair_center    legacy 边缘法
│   │   ├── fit_template_center.m           PSF-aware 模板法 (varpro+QR+LM, 禁 inv)
│   │   ├── template_center_covariance.m    Schur complement → σ_fit
│   │   ├── solve_linear_nuisance_qr / template_objective_center_only / template_jacobian_center_analytic|_fd
│   │   ├── compute_sigma_used / lookup_template_uncertainty_lut
│   │   ├── render_template_patch / render_ideal_pattern_mask / build_psf_kernel_gaussian / apply_psf_to_template / ncc_initial_center
│   │   └── (legacy 辅助) extract_radial_edges / extract_1d_edges / extract_R7_edges_relaxed / fit_R7_only / huber_irls / fit_background_plane
│   ├── per_z/per_zpoint.m             单 z 聚合 (N 帧 → 均值 ± 四类 σ)
│   ├── telecentricity/               per_feature_round(跨 z WLS) + compute_uncertainty_raw(k=2 预算)
│   │                                 + global_synth + combine_object_image_verdict + fit_truth_slope_equal_weight
│   ├── viz/                          uz_vz / residuals / budget / sigma_centroid / pattern_summary
│   └── utils/ensure_output_dir.m
├── simulate/                    仿真 (依赖 solve/)
│   ├── core/                         simulate_feature_patch / render_* / apply_PSF / add_background_and_noise
│   │                                 / build_stress_params / compute_stage_runout_truth / build_grid_layout
│   ├── drivers/                      run_pattern_telecentricity / get_default_field_grid
│   ├── glue/                         attach_truth_snapshot / add_fit_alias_fields / add_algorithm_qc_alias_fields
│   │                                 / attach_template_shadow_fit   (truth/alias/shadow, 仅仿真验证用)
│   ├── report/ write_summary_json / write_chinese_report     viz/ save_simulation_with_overlay     octave_compat/imgaussfilt
├── reliability/                 可信度 (依赖 solve/ + simulate/)
│   ├── mc/  get_mc_preset / build_mc_jobs / make_mc_record_template / run_single_mc_fit
│   │        / run_nominal_mc_matrix / validate_nominal_deliverable / run_sigma_model_probe
│   ├── probes/ probe_*               run_nominal_validation.m(瘦身驱动: harness→records→validate)
├── tests/  run_all_tests.m / test_no_inv_usage.m / (sim|fit|integration|e2e|mc 按层组织)
├── demos/  run_end_to_end_demo.m 等
├── code_test.m / run_all_tests.m
└── *.md   README / PROJECT_SPEC / ERROR_LOG / CONTEXT / HANDOFF / HOW_TO_USE / TASK6_SIGMA_MODEL
```

---

## 11. 运行环境

- **MATLAB R2020a+** (推荐 R2021a+, 用 `arguments` / `jsonencode 'PrettyPrint'`)
- 兼容 **GNU Octave 6.x+** (需 image package 或 `octave_compat/`)
- 必需：Image Processing Toolbox (`imgaussfilt` / `normxcorr2`)
- 必需：Optimization Toolbox (`lsqnonlin`)
- **禁用**：Statistics / Signal Processing Toolbox (已自实现 Huber / findpeaks)

---

## 12. V0-V3 验收级别 (A2 单帧拟合, legacy 算法)

历史上对 A2 单帧 fit 定义的分级精度目标 (沿用至今):

| 级别 | 条件 | 中心精度 | 环检出 |
|---|---|---|---|
| V0 | z=0, 无噪声, 无 tilt | < 0.005 pix | 7 环全检 |
| V1 | z=0, σ_noise=20 DN, 默认 tilt | < 0.02 pix | 7 环全检 |
| V2 | z=±0.5 mm, σ_noise=20 DN | < 0.03 pix | ≥ 6 环 |
| V3 | z=±1.5 mm, σ_noise=20 DN | < 0.10 pix, 不崩溃 | ≥ 4 环, 允许 R5/R6 unresolved |

V3 允许 paired_unresolved 但代码不能崩溃. `simulation_uncertainty_test/` 模块按此口径做 (z, N) 扫描验收.

Task 5/6 引入 coverage / acceptance table 后, 这些口径会扩展到 A1/A2/A3/A4/B1-B5 全套.

---

## 13. 一句话状态

**Task 0–2 已落地，legacy 行为零破坏，模板渲染 + NCC 基础设施就位但未接入主拟合。下一步是 Task 3（template centroid fit, shadow mode 并行输出 diagnostics）。详见 [HANDOFF.md](./HANDOFF.md)。**
