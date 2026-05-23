# LS 双远心镜筒远心度测试 — 仿真与拟合工具集 (v0.1.1+)

> 本仓库为 **LS 双远心镜筒远心度 ≤ 0.20 mrad** 验证项目的算法实现。
> v0.1.1 聚焦 **A2 同心圆靶标局部图像仿真 + 拟合**；本增量在保持 A2 接口
> 100% 兼容的前提下，新增 **A1/A3/A4 同心圆** 与 **B1..B5 十字线** 的
> 仿真-识别-拟合，以及 **相邻图案串扰扫 z** 实验骨架。
>
> 项目背景、硬件参数、A2 几何、接口契约、PSF 模型、QC 阈值与硬性规则的完整定义见
> [`PROJECT_BACKGROUND (2).md`](./PROJECT_BACKGROUND%20(2).md)。**冻结版本：v0.1.1，2026-05-19**。

---

## 新增模块速览 (v0.1.1+)

| 类别 | 文件 | 作用 |
|---|---|---|
| 仿真 | `src/simulation/render_concentric_circles.m` | A1/A2/A3/A4 通用 7 环渲染 (R 数组化) |
| 仿真 | `src/simulation/render_crosshair.m`          | B 类单/双线十字渲染 |
| 仿真 | `src/simulation/render_feature_canvas.m`     | 同心圆/十字/复合 (九宫格、成对) 统一渲染入口 |
| 仿真 | `src/simulation/simulate_feature_patch.m`    | 通用单/复合特征仿真主入口 (PSF + 下采样 + 噪声) |
| 仿真 | `src/simulation/build_feature_spec.m`        | 按 A1..A4/B1..B5 名字构造 feature_spec |
| 仿真 | `src/simulation/build_grid_layout.m`         | 3×3 九宫格 9 个图案的相对偏移 |
| 拟合 | `src/fit/fit_concentric_center.m`            | 通用 A 类同心圆拟合 (从 fit_A2_center 抽出) |
| 拟合 | `src/fit/extract_1d_edges.m`                 | 1-D profile 边缘检测 (sub-pixel) |
| 拟合 | `src/fit/fit_crosshair_center.m`             | B 类: 横纵投影 + 边缘对拟合 + 兜底单峰 |
| 拟合 | `src/fit/fit_feature_center.m`               | 按 feature_spec.type 调度通用拟合 |
| 串扰 | `src/integration/run_pair_crosstalk.m`       | 单对 (target, neighbor) 扫 z, 输出 bias 曲线 |
| 串扰 | `demos/demo_crosstalk_pair_sweep.m`          | 36 对全组合扫描, 输出 CSV + PNG |
| 串扰 | `demos/demo_crosstalk_single_pair.m`         | 单对快速 demo |
| 渲染 | `demos/demo_simulate_all_features.m`         | 9 个图案 z=0 渲染总览 |
| viz  | `viz/plot_crosstalk_curves.m`                | bias / Δu / Δv vs z 曲线 |

A2 历史接口 `simulate_A2_patch` / `fit_A2_center` 均改为薄包装, 输出与原版
bit-exact 兼容 (回归测试 `test_simulate_feature_patch_bit_exact` 守护).

### 串扰判据

`bias = max(|Δu|, |Δv|) > cfg.crosstalk_bias_threshold_factor × cfg.qc_sigma_center_max_pix`
(默认 3 × 0.1 = 0.3 pix). `run_pair_crosstalk` 按 |z| 升序记录首个越阈的 z
作为 `z_crosstalk_mm`.

### 快速跑串扰单对

```matlab
res = demo_crosstalk_single_pair('A2', 'A1');   % 默认 target=A2, neighbor=A1
% 输出: output/crosstalk_single/ct_A2_with_A1.png
```

### 跑 36 对全组合

```matlab
summary = demo_crosstalk_pair_sweep('output');
% 输出: output/crosstalk_sweep/crosstalk_summary.csv
%       output/crosstalk_sweep/curves/ct_<target>_with_<neighbor>.png
```

### 多 pattern 远心度反算 (per (pattern, field_point), isolated)

实测时由调用方负责视场分割, 每个 ROI 喂入算法时附带 (pattern_name, field_uv).
仿真验证用九宫格作为占位符位置.

```matlab
% 默认 v0.1.1 兼容: pattern_list = {'A2'}
run_end_to_end_demo();

% 跑 9 patterns 各自反算 (共享 truth θ_x=0.10 mrad)
run_end_to_end_demo('output', struct( ...
    'pattern_list', {{'A1','A2','A3','A4','B1','B2','B3','B4','B5'}}, ...
    'truth', struct('theta_x_obj_truth_mrad', 0.10, ...
                    'theta_y_obj_truth_mrad', 0.00)));
% 输出: output/e2e_demo/per_pattern_<name>/  (各自 uz_vz.png / residuals.png / budget.png)
%       output/e2e_demo/summary_table.csv    (9 patterns 反算结果汇总)
%       output/e2e_demo/summary_theta_xy.png (vs truth 对比柱状图)
```

直接对单 (pattern, field) 调驱动:

```matlab
cfg = cfg_default();
field_uv = struct('u_sensor_pix', cfg.sensor_center_u_pix, ...
                  'v_sensor_pix', cfg.sensor_center_v_pix, 'field_id', 1);
truth = struct('theta_x_obj_truth_mrad', 0.10, 'theta_y_obj_truth_mrad', 0);
res = run_pattern_telecentricity('B3', field_uv, truth, cfg, ...
        struct('N_frame', 30, 'N_round', 1, 'verbose', true));
% res.theta_x_recovered_mrad, res.summary.uncertainty_budget, res.verdict_str
```

### 多 pattern 算法精度 / N_required 分析

```matlab
% v0.1.1 兼容: 单 A2
[stats, frames, out] = run_uncertainty_test();

% 多 pattern: 每 pattern 独立子目录 + 顶层对比表
[all_stats, all_runs, out] = run_uncertainty_test(struct( ...
    'pattern_list', {{'A1','A2','B3','B5'}}));
% 输出: <out>/<pattern>/figures/...  (各 pattern 自己的 7 张图 + report.md)
%       <out>/multi_pattern_summary.csv   (z × N × pattern)
%       <out>/multi_pattern_summary.md    (σ_repeat / N_required 透视表)
%       <out>/figures/compare_*.png       (跨 pattern 对比)
```


---

## 1. 项目功能

- **仿真侧 (simulation)** — 给定真中心、离焦量、背景倾斜、噪声等参数，生成
  带 PSF 模糊与 12-bit 量化的局部 A2 灰度图（uint16 N×N）并附带真值快照。
- **拟合侧 (fit)** — 从 12-bit 局部图反推 A2 同心圆中心 `(u_c, v_c)`、
  标定 scale、各项不确定度，并输出 QC 结论。具备大离焦下的 R7-only 兜底路径。
- **集成侧 (integration)** — 单 z 点多帧聚合 → 多 z 点 WLS 斜率拟合 →
  远心度反算 → 不确定度预算 (k=2) → object/image 通否判定。
- **可视化 (viz) / Demo / 测试** — 端到端 demo、注入指定远心角的全流程演示、
  C0/C1/C4 验证 case、各模块单元测试和静态检查 (禁 `inv()`)。

---

## 2. 目录结构

```
.
├── README.md                       本文件
├── PROJECT_BACKGROUND (2).md       共享背景文档 (v0.1.1, 接口契约/硬性规则)
├── cfg/
│   └── cfg_default.m               全局配置 (所有阈值的唯一来源)
├── src/
│   ├── simulation/                 仿真侧 6 函数
│   │   ├── simulate_A2_patch.m         主入口: 6 步流水线
│   │   ├── render_A2_analytical.m      超采样画布二值同心圆解析渲染
│   │   ├── compute_psf_sigma.m         PSF σ (几何离焦 ⊕ Airy 经验合成)
│   │   ├── apply_PSF.m                 各向同性 Gaussian 卷积包装
│   │   ├── add_background_and_noise.m  背景平面 + 高斯噪声 + 12-bit 量化
│   │   └── fourier_shift2.m            备用: FFT 相位法子像素位移
│   ├── fit/                        拟合侧 6 函数
│   │   ├── fit_A2_center.m             主入口: 10 步流水线 (含 Tier-2 兜底)
│   │   ├── extract_radial_edges.m      径向梯度峰检测 + R5/R6 paired-edge
│   │   ├── fit_background_plane.m      Huber 平面拟合 (一阶, 必要时升二阶)
│   │   ├── huber_irls.m                自实现 Huber-IRLS 鲁棒回归 (禁 inv)
│   │   ├── extract_R7_edges_relaxed.m  Tier-2: 仅检测 R7, 阈值/窗口随 σ_PSF 缩放
│   │   └── fit_R7_only.m               Tier-2 兜底: R7-only 2 参数拟合
│   ├── integration/                集成侧 7 函数
│   │   ├── validate_cfg.m              cfg 完整性 / 取值范围校验
│   │   ├── per_zpoint.m                单 z 点多帧聚合 + 四类 σ_mean
│   │   ├── per_feature_round.m         多 z 点 WLS 斜率拟合 + 远心度
│   │   ├── compute_uncertainty_raw.m   不确定度合成 (k=2 扩展)
│   │   ├── compute_stage_runout_truth  stage runout 真值 → sensor 位移
│   │   ├── global_synth.m              多 round/feature 聚合 + verdict
│   │   └── combine_object_image_verdict 合并 object/image 模式最终判定
│   └── utils/
│       └── ensure_output_dir.m         显式 mkdir 工具 (硬性规则 §11-10)
├── viz/                            出图与文件输出 9 函数
│   ├── save_raw_image.m                16-bit PNG 单帧保存
│   ├── plot_raw_row.m                  多 z 原图行拼图
│   ├── plot_annot_row.m                多 z 标注图行拼图
│   ├── plot_patch_with_centroid.m      单 patch 质心 + 理论环
│   ├── plot_edge_detection.m           边缘点按环染色
│   ├── plot_centroid_trajectory.m      u-v 平面质心轨迹
│   ├── plot_uz_vz_fit.m                u(z)/v(z) 拟合直线
│   ├── plot_residuals.m                u/v 残差 vs z
│   └── plot_uncertainty_budget.m       不确定度预算条形图
├── demos/                          可运行 demo 6 个
│   ├── demo_simulate_A2.m              5 个 z 档的仿真总览
│   ├── demo_fit_A2_on_synthetic.m      拟合侧自洽多档演示
│   ├── demo_telecentricity_0p2mrad.m   注入指定远心角的全流程可视化
│   ├── demo_z_range_sweep.m            z 范围扫描数据表 (v0.1 占位)
│   ├── run_end_to_end_demo.m           端到端 demo (注入 θ_x=0.10 mrad)
│   └── run_validation_C0_C1_C4.m       C0/C1/C4 三个验证 case
├── tests/                          单元/端到端/静态测试
│   ├── run_all_tests.m                 统一入口 (verbose 可选)
│   ├── test_no_inv_usage.m             静态检查: 全项目禁 inv()
│   ├── sim/                            仿真单测 (PSF σ, patch)
│   ├── fit/                            拟合单测 (huber, bg, edges, V0~V3)
│   ├── integration/                    集成单测 (zpoint, fres, U, synth, verdict, cfg)
│   └── e2e/                            端到端 C0 / C1 / C4
└── octave_compat/                  Octave 后备实现 (findpeaks, imgaussfilt)
```

---

## 3. 主要模块职责与数据流

```
                       cfg_default ──┐
                                     ▼
truth (注入真值) ──► simulate_A2_patch ──► patch.I_DN (uint16, 12-bit)
                                              │
                                              ▼
                                       fit_A2_center
                                              │  (含 Tier-2: fit_R7_only)
                                              ▼
                                  frame_result (含 u_c, v_c, σ, QC)
                                              │  × N_frame
                                              ▼
                                        per_zpoint ─► 4 类 σ_mean
                                              │  × N_z
                                              ▼
                                     per_feature_round ─► k_x, k_y, θ_raw
                                              │  × N_round × feature
                                              ▼
                          global_synth ─► theta_raw_max + U_raw_k2 + verdict
                                              │
                                              ▼
                          combine_object_image_verdict ─► final
```

| 模块 | 入口函数 | 输入 | 输出 | 关键算法 |
|---|---|---|---|---|
| 配置 | `cfg_default` | — | cfg struct | 所有阈值，**唯一**来源 |
| 仿真 | `simulate_A2_patch` | params, cfg | patch (uint16, 12-bit + 真值快照) | 解析渲染 + PSF + 下采样 + 噪声 + 量化 |
| 拟合 | `fit_A2_center` | I_DN, 中心初值, cfg, [z_mm] | result (u_c, v_c, σ, QC) | 背景 Huber → 梯度峰 → lsqnonlin 同心圆 → QR cov |
| 单 z 聚合 | `per_zpoint` | frame_results | zres (4 类 σ_mean) | QC/NaN/3σ 剔除 + lag-1 N_eff |
| 多 z 拟合 | `per_feature_round` | zpoint_results, test_mode | fres (k, θ_raw, U) | WLS QR + external scatter scaling |
| 不确定度 | `compute_uncertainty_raw` | fres, cfg, u_rep | U (含 budget_table) | 3 项 RSS + 矢量灵敏度合成, k=2 |
| 全局聚合 | `global_synth` | all_fres | summary (theta_max, verdict) | 按 (zone, feature) 分组, median |
| 最终判定 | `combine_object_image_verdict` | summary_obj, summary_img | final.verdict | (theta + U_k2) ≤ θ_spec |

---

## 4. 运行环境与依赖

### 4.1 运行环境

- **MATLAB** R2020a 及以上（推荐 R2021a+，使用 `arguments` 块、`hypot`、`datetime` 等内置函数）。
- 兼容 **GNU Octave 6.x+**（需 `image` package 提供 `imfilter` / `imgaussfilt`，
  或直接使用 `octave_compat/` 内的纯 m 实现）。

### 4.2 工具箱依赖

| 工具箱 | 用途 | 必需性 |
|---|---|---|
| Image Processing Toolbox | `imgaussfilt`（仿真侧 PSF 卷积） | **必需**（或使用 octave_compat shim） |
| Optimization Toolbox | `lsqnonlin`（拟合侧主求解器） | **必需**（用于 fit_A2_center / fit_R7_only） |
| Signal Processing Toolbox | — | **禁用**（峰检测自实现，见硬性规则 §11-4） |
| Statistics Toolbox | — | **禁用**（Huber 自实现，见硬性规则 §11-4） |

### 4.3 安装与路径

仓库为纯 MATLAB 源码，无构建步骤。首次使用：

```matlab
% 在 MATLAB 控制台中, 进入项目根目录后:
addpath('cfg');
addpath(genpath('src'));
addpath('viz');
addpath('demos');
addpath('tests');
% 如使用 Octave:
% addpath('octave_compat');
```

（各 demo / test 函数内部已自行 `addpath`，可直接调用。）

---

## 5. 配置方法

所有阈值集中在 `cfg/cfg_default.m`。**严禁** 在函数体内出现魔法数（硬性规则 §11-2）。

```matlab
cfg = cfg_default();         % 读取默认配置 (v0.1.1)
cfg.sim_default_window_pix = 256;     % 例: 改小仿真窗口
cfg.qc_sigma_center_max_pix = 0.05;   % 例: 收紧单帧 σ_center QC
[ok, msg] = validate_cfg(cfg);        % 必须先校验
assert(ok, msg);
```

常用调节字段（详见 `cfg_default.m` 内的逐项注释）：

| 字段 | 默认 | 含义 |
|---|---|---|
| `M_dimless` | -1 | 镜筒放大率 (±1) |
| `p_um_per_pix` | 2.5 | 像素间距 (μm) |
| `NA_obj_dimless` | 0.068 | 物方数值孔径 |
| `lambda_um` | 0.625 | 主波长 (μm) |
| `A2_R_um` | [15.6, 31.3, 62.5, 70.3, 117.2, 121.1, 250] | 7 个边缘半径 (μm) |
| `z_nominal_mm` | -1.5:0.5:1.5 | z 扫描点 (mm) |
| `sim_oversample` | 10 | 仿真画布过采样倍率 |
| `psf_airy_sigma_factor` | 0.42 | Airy → Gaussian 经验系数 |
| `fit_edge_num_angles` | 720 | 径向边缘角度采样数 |
| `fit_paired_min_gap_pix / max_gap_pix` | 1.0 / 2.5 | R5/R6 paired_resolved 距离范围 |
| `fit_paired_weight_factor` | 0.7 | paired_resolved 权重折减 |
| `qc_rms_fit_max_pix / qc_sigma_center_max_pix` | 0.3 / 0.1 | 单帧 QC 上限 |
| `theta_spec_mrad` | 0.20 | 远心度规格 |
| `U_raw_target_k2_mrad` | 0.05 | 不确定度目标 (k=2) |

---

## 6. 使用示例

### 6.1 生成单张仿真 patch

```matlab
cfg = cfg_default();
params = struct( ...
    'u_true_pix',           256.3, ...
    'v_true_pix',           256.5, ...
    'z_defocus_mm',         0.0, ...
    'bg_DN',                2500, ...
    'bg_tilt_u_DN_per_pix', 0.5, ...
    'bg_tilt_v_DN_per_pix', -0.3, ...
    'sigma_noise_DN',       20, ...
    'window_size_pix',      512, ...
    'seed',                 uint32(42));

patch = simulate_A2_patch(params, cfg);   % patch.I_DN: uint16 512×512
```

### 6.2 在 patch 上拟合中心

```matlab
result = fit_A2_center(patch.I_DN, 256, 256, cfg);
fprintf('u_c=%.4f, v_c=%.4f, sigma_u=%.4f, sigma_v=%.4f, QC=%s\n', ...
    result.u_c_pix, result.v_c_pix, ...
    result.sigma_center_u_pix, result.sigma_center_v_pix, ...
    result.qc_reason);

% 大离焦时启用 Tier-2 兜底 (传入 z_mm):
result = fit_A2_center(patch.I_DN, 256, 256, cfg, 1.5);
```

### 6.3 端到端 demo

```matlab
% 注入 θ_x_obj = 0.10 mrad, 跑完仿真→拟合→集成 pipeline, 验证反算精度
final = run_end_to_end_demo('output');     % 结果写入 output/e2e_demo/

% 指定远心角的全流程可视化
final = demo_telecentricity_0p2mrad(0.20, 0.00, 'output');

% C0/C1/C4 三个验证 case (各 3 个 seed)
results = run_validation_C0_C1_C4('output');
```

### 6.4 跑全部测试

```matlab
run_all_tests();             % 默认 verbose
results = run_all_tests(false);   % 安静模式, 返回结果表
```

---

## 7. 输入输出契约

### 7.1 `simulate_A2_patch` (PROJECT_BACKGROUND §5.1)

**输入 `params`** (struct, 必填字段)：
`u_true_pix, v_true_pix, z_defocus_mm, bg_DN, bg_tilt_u_DN_per_pix,
bg_tilt_v_DN_per_pix, sigma_noise_DN, window_size_pix(可选), seed(uint32)`

**输出 `patch`** (struct)：
`I_DN(uint16 N×N), u_true_pix, v_true_pix, params_snapshot, window_size_pix,
window_origin_u_pix, window_origin_v_pix, psf_sigma_used_pix`

### 7.2 `fit_A2_center` (PROJECT_BACKGROUND §5.2)

**输入** ：`I_DN(uint16/double), u_init_pix, v_init_pix, cfg, [z_mm]`

**输出 `result`** (字段顺序固定)：
`u_c_pix, v_c_pix, sigma_center_u_pix, sigma_center_v_pix, scale_pix_per_um,
rms_fit_pix, n_edge_points, n_rings_detected, n_rings_paired_unresolved,
qc_pass, qc_reason, diagnostics`

### 7.3 集成层 struct 分组字段 (PROJECT_BACKGROUND §5.3, **必须**含)

`zone_id_str(='T3'), feature_id(int), round_id(int), test_mode_str('object'|'image')`

---

## 8. 验收等级与典型量级

| 级别 | 条件 | 中心精度目标 | 环检出 |
|---|---|---|---|
| V0 | z=0, 无噪, 无 tilt | < 0.005 pix | 7 |
| V1 | z=0, σ_noise=20 DN, 默认 tilt | < 0.02 pix | 7 |
| V2 | z=±0.5 mm, σ_noise=20 DN | < 0.03 pix | ≥ 6 |
| V3 | z=±1.5 mm, σ_noise=20 DN | < 0.10 pix, 不崩 | ≥ 4 (允许 R5/R6 unresolved) |

PSF σ 典型量级（NA=0.068, λ=0.625, p=2.5）：
- z=0 mm: σ_PSF ≈ 0.94 μm = 0.38 pix（Airy 主导）
- z=±0.5 mm: σ_PSF ≈ 17.0 μm = 6.8 pix
- z=±1.5 mm: σ_PSF ≈ 51 μm = 20.4 pix（**E5/E6 必粘连**，触发 paired_unresolved 或 Tier-2）

---

## 9. 注意事项

1. **硬性规则**（必须遵守，详见 PROJECT_BACKGROUND §11）：
   - 所有变量名带单位后缀：`_pix`, `_um`, `_mm`, `_mrad`, `_DN`；
   - **阈值全部来自 cfg**，函数体内禁止魔法数；
   - **禁用 `inv()`**；线性求解用左除 `\`、QR 或 Cholesky；
   - 不使用 Statistics / Signal Processing Toolbox 中的 `robustfit`, `findpeaks` 等
     （已自实现或在 `octave_compat/` 提供 shim）；
   - 输出 uint16 12-bit 范围 0–4095；坐标 1-based MATLAB 习惯；
   - 显式 `rng(seed)`；
   - 所有 demo / test 第一个参数为 `output_dir_base`，函数开头显式
     `ensure_output_dir(base, sub)` 创建子目录；
   - 集成 struct **必须含** `zone_id_str/feature_id/round_id/test_mode_str`；
   - WLS 顺序：NaN 删除 → sigma floor → `w_sqrt` → QR → 检查 `rcond` →
     解 `beta` → external scatter scaling；
   - R5/R6 paired-edge：**禁止**一个梯度峰复用给两个边缘。

2. **stage runout 命名约定**（v0.1.1 严格区分，不混用）：
   - `truth.stage_apparent_*_mrad`（仿真注入）→ 进入 apparent θ，**不扣除**；
   - `cfg.u_stage_residual_*_mrad`（标定残差）→ 进入 U_raw_k2 预算。

3. **PSF 模型**：v0.1 仅为 **算法压力测试近似**（几何离焦 ⊕ Airy 经验 Gaussian），
   不是物理光学严格 PSF；不含像差/光阑形状/相干衍射。v0.2 可升级。

4. **数值断言**：测试中**严禁“目视检查”** 类描述，必须使用 `assert`（硬性规则 §11-13）。

5. **`feature_mask_margin_pix`**：v0.1 固定 60 pix（覆盖 z=±1.5 mm 最坏 PSF 尾翼）。
   缩小 z 范围或改 PSF 时应同步评估。

6. **Tier-2 退化路径**：`fit_A2_center` 第 5 参数传入 `z_mm` 才会启用 R7-only 兜底；
   实测时应传对焦读数。`qc_reason='ok_degraded_R7_only'` 标识退化通过。

---

## 10. 维护建议

1. **新增参数** 必须先加到 `cfg_default.m` 并在 `validate_cfg.m` 增加校验，
   再在 `PROJECT_BACKGROUND.md` 第 6 章同步登记，最后才在功能代码中使用。
2. **接口字段** 不可随意增减；如需扩展，先评估是否破坏 `frame_result`、
   `zpoint_result`、`fres`、`summary` 的 schema 兼容性，必要时升小版本号。
3. **新增模块** 时，请保持 “阈值走 cfg / 禁 inv / 单位后缀 / 显式 rng”
   四条硬性规则；测试覆盖率优先于代码量。
4. **PSF 升级** (v0.2)：建议把 `compute_psf_sigma` 抽象为可插拔策略
   （`cfg.psf_model_str = 'gauss_v1' | 'airy_disk_v2' | 'measured'`），
   保持 `simulate_A2_patch` 的接口不变。
5. **R5/R6 paired-edge 升级** (v0.2)：当前为简化"双峰搜索"，
   可升级为双 erf 局部模型 + BIC/F-test 判定，预留 `cfg.fit_paired_split_method_str`。
6. **绘图函数** 默认 `show_fig=false`、仅写 PNG，便于服务端无显示环境运行；
   弹窗交互仅 demo 使用。
7. **回归测试**：每次 PR 前跑 `run_all_tests()` 与 `test_no_inv_usage()`；
   端到端基准用 `run_validation_C0_C1_C4`。

---

## 11. 版本与文档

- 算法接口 / 阈值 / 硬性规则的权威定义： [`PROJECT_BACKGROUND (2).md`](./PROJECT_BACKGROUND%20(2).md)（v0.1.1 已冻结）。
- 验收清单见背景文档 §12。
- 任何字段含义不一致时以 **背景文档** 为准；本 README 只做使用引导和总览。
