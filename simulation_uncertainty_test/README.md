# simulation_uncertainty_test — 拟合不确定度 / 真值误差 vs (z, N) 测试模块

> 独立运行的仿真测试模块。在**不修改任何现有代码**的前提下，定量评估
> `fit_A2_center` 在「**离焦量 × 拍摄帧数**」二维空间内的拟合表现，
> 输出统计表、6 张图、Markdown 报告与全量 MAT 存档。

---

## 1. 模块目的

回答两类工程问题：

1. **「离焦多大算法还撑得住？」** — RMS error / σ_repeat 随 z 的退化曲线；
2. **「拍多少帧才够？」** — σ_mean 随 N 的收敛速度，配合 σ_repeat 看可重复性。

附带：

- 验证算法**自报 σ_fit**（QR 协方差给出）与**实际帧间 σ_repeat** 是否一致；
- 统计大离焦下 QC 通过率与 Tier-2 R7-only 兜底触发率；
- 检验是否符合 V0–V3 验收精度目标。

### 1.1 本模块**不**测什么（重要）

**本模块的远心度真值 θ ≡ 0**（注入意义上）。具体：

- 真中心**对所有 z 固定** = `W/2 + (δ_u, δ_v)`，**不随 z 漂移**；
- 而远心度的物理体现是「真中心随 z 线性漂移」（`Δu_true(z) = θ·z / sens`）；
- 因此本模块仿真出的 patch 序列对应 θ_x = θ_y = 0、stage runout = 0。

`delta_u_pix / delta_v_pix` 是**亚像素位置偏移**，目的是让真中心不落在整像素上，
以检验亚像素拟合能力；**与远心度无关**。

如需测远心度反算精度，使用项目已有脚本：

| 已有脚本 | 注入 | 输出 |
|---|---|---|
| `demos/run_end_to_end_demo` | θ_x_obj = 0.10 mrad | 端到端反算 + verdict |
| `demos/demo_telecentricity_0p2mrad(θx, θy)` | 任意 (θx, θy) | 全流程可视化 |
| `demos/run_validation_C0_C1_C4` | C0(θ=0)/C1(θ=0.1)/C4(stage=0.1) | 数值断言 PASS/FAIL |

这些脚本走完整 `per_zpoint → per_feature_round → global_synth` 路径，
而**本模块只调 `fit_A2_center` 一个函数**，专注「单帧 (u, v) 拟合能力」的细粒度刻画。

---

## 2. 测试原理

```
对每个 z ∈ z_list_mm:
    固定真中心 (W/2 + δ_u, W/2 + δ_v)        ← δ 为亚像素偏移, 检验亚像素能力
    for frame_id = 1 .. N_max:               ← N_max = max(N_frames_list)
        seed = seed_base + iz·1e5 + frame_id  ← 每帧种子独立
        patch = simulate_A2_patch(params, cfg) ← 用现有仿真函数
        result = fit_A2_center(I_DN, init, init, cfg, [z_mm])
                                              ← 启用 Tier-2 时第 5 参传 z_mm
        记录 u_c, v_c, σ_u, σ_v, qc_pass, ...

对每个 (z, N) ∈ z_list × N_frames_list:
    取前 N 帧 (前缀子集, 保证子集嵌套关系)
    过滤 qc_pass=true, 然后:
        bias       = mean(u_c_fit - u_true)
        rms_error  = sqrt(mean((u_c_fit - u_true)²))
        max_abs_err= max(|u_c_fit - u_true|)
        sigma_fit  = sqrt(mean(sigma_center²))    ← 算法自报 σ 的 RMS
        sigma_repeat = std(u_c_fit)               ← 帧间散布
        sigma_mean = sigma_repeat / sqrt(N)       ← 均值的不确定度
        qc_pass_rate, tier2_trigger_rate, n_rings_mean
```

**核心约定**：

- **真值已知**（仿真注入），故误差直接是 `u_c_fit − u_true_pix`，单位 pix。
- **每帧种子独立** → 跨帧 IID 假设成立 → `σ_mean ∝ 1/√N` 应成立（验证用收敛曲线）。
- **N=10/30/50 是 N=100 的前缀子集** → 同条件下不同 N 的结果在物理上一致，不互相独立采样。

### 2.1 单帧 std `s_u` vs N_frame 平均后的 σ_mean（5.1.5 关键概念）

| 概念 | 定义 | 物理含义 | 本模块字段 |
|---|---|---|---|
| **单帧 std** `s_u` | `std(u_c_j across N_static frames)` | 单次拍摄+拟合得到的中心估计的离散程度（噪声+算法的"抖动幅度"） | `sigma_repeat_u_pix` |
| **N 帧平均后均值不确定度** `σ_u_mean` | `s_u / √N_frame` | 把 N_frame 帧拟合中心**取平均**后，该平均值的不确定度 | `sigma_mean_u_pix` |

**为什么除以 √N**：N 个 IID 样本的**均值**的标准差按中心极限定理是单样本 std ÷ √N。
所以"拍 N 帧取均值"等价于把不确定度缩小 √N 倍。

**5.1.5 流程**：
1. 用大量帧（N_static=300 或 1000）测准 `s_u` 基线；
2. 折算到目标帧数 `σ_u_mean = s_u / √N_frame`；
3. 判据：`max(σ_u_mean, σ_v_mean) ≤ 0.02 pix`。

**反推每 z 所需帧数**（本模块的核心交付）：
```
σ_mean ≤ criterion
⇒ s_u / √N_required ≤ criterion
⇒ N_required(z) = ⌈(s_u(z) / criterion)²⌉
```

即对每个离焦位置 z：
- 测出 `s_u(z)`（用本模块仿真 N_max=100 帧得到）；
- 算 `N_required(z) = ⌈(s_u(z) / 0.02)²⌉`；
- 这就是"在该 z 下需要拍多少帧才能达到 0.02 pix 精度"。

输出在 `report.md` B 节表格 + `fig_n_required.png`。

---

## 3. 目录结构

```
simulation_uncertainty_test/
├── README.md                       本文件
├── .gitignore                      忽略 results/ (运行时产物)
├── config_test.m                   全部测试参数 (一处改动)
├── run_uncertainty_test.m          主入口 (一键运行)
├── core/
│   ├── simulate_frame_set.m        对单个 z 仿真+拟合 N_max 帧
│   ├── compute_statistics.m        聚合成 stats_table (一行 = 一个 (z, N))
│   ├── save_results.m              MAT + CSV + log 输出
│   └── generate_report.m           5.1.5 准入 + V0-V3 + N_required 综合报告
├── viz/
│   ├── plot_error_bar_vs_z.m       图 1: RMS error vs z, 每条线一个 N
│   ├── plot_sigma_comparison.m     图 2: σ_fit vs σ_repeat 对比
│   ├── plot_heatmaps.m             图 3: z × N 热力图 (6 panel)
│   ├── plot_boxplot.m              图 4: 误差箱线图 (自实现)
│   ├── plot_scatter_cloud.m        图 5: (u_c, v_c) 散点云 + σ 椭圆
│   ├── plot_convergence.m          图 6: σ_mean vs 1/√N 收敛
│   ├── plot_n_required.m           图 7: N_required(z) 条形/折线图
│   └── export_markdown_table.m     stats_table.md 导出
└── results/                        运行时生成 (gitignored)
    └── <YYYYMMDD_HHMMSS>/
        ├── raw_results.mat
        ├── stats_table.csv
        ├── stats_table.md
        ├── per_frame_table.csv
        ├── report.md               5.1.5 准入 / V0-V3 / N_required 综合判定
        ├── run_log.txt
        └── figures/
            ├── fig_error_bar_vs_z.png
            ├── fig_sigma_comparison.png
            ├── fig_heatmaps.png
            ├── fig_boxplot.png
            ├── fig_scatter_cloud.png
            ├── fig_convergence.png
            └── fig_n_required.png
```

---

## 4. 参数含义（`config_test.m`）

### 4.1 扫描条件

| 字段 | 默认值 | 含义 |
|---|---|---|
| `z_list_mm` | `-2:0.5:2` | 离焦量列表 (mm)；可改密 / 改稀疏 / 不对称 |
| `N_frames_list` | `[10, 30, 50, 100]` | 帧数列表；任意正整数序列均可 |
| `N_max` | `max(N_frames_list) = 100` | 每个 z 实际仿真该帧数（自动派生，不需手填） |

### 4.2 真值（注入到仿真）

| 字段 | 默认值 | 含义 |
|---|---|---|
| `delta_u_pix` | `0.37` | **真中心相对窗口几何中心的亚像素偏移 (pix)**。不是远心度参数；用于检验亚像素拟合能力。绝对值小于 1 即可，非零、非整像素最佳。 |
| `delta_v_pix` | `-0.42` | 同上，v 方向。 |

真中心 `u_true_pix = W/2 + delta_u_pix`，`W = window_size_pix`。

### 4.3 仿真参数（透传给 `simulate_A2_patch`）

| 字段 | 默认值 | 含义 |
|---|---|---|
| `bg_DN` | `2500` | 平均背景灰度 (DN，12-bit 域)。 |
| `sigma_noise_DN` | `20` | 高斯等效噪声 std (DN)；与 cfg 默认值一致。 |
| `bg_tilt_u_DN_per_pix` | `0.5` | **背景沿 u 方向的线性灰度倾斜 (DN/pix)**。模拟相机/光源/渐晕导致的非均匀背景，使背景拟合非平凡。 |
| `bg_tilt_v_DN_per_pix` | `-0.3` | 同上，v 方向。 |
| `window_size_pix` | `512` | 仿真/拟合窗口大小，与 `cfg.fit_window_pix` 一致。 |

### 4.4 拟合控制

| 字段 | 默认值 | 含义 |
|---|---|---|
| `enable_tier2` | `true` | 是否给 `fit_A2_center` 传 `z_mm` 启用 R7-only 兜底。`true` 反映实际部署性能；`false` 测试纯 Tier-1 算法边界。 |

### 4.4.1 5.1.5 准入判据

| 字段 | 默认值 | 含义 |
|---|---|---|
| `criterion_sigma_mean_pix` | `0.02` | **5.1.5 准入判据阈值** σ_mean ≤ 此值即 PASS。改这一个字段就改了 stats_table 的 `N_required` 列、`criterion_pass` 列、`report.md` 全部判定、`fig_n_required.png` 标线。 |

### 4.5 种子与输出

| 字段 | 默认值 | 含义 |
|---|---|---|
| `seed_base` | `uint32(20260601)` | 帧种子基底；实际帧种子 = `seed_base + iz·1e5 + frame_id`，跨 z 跨帧唯一。 |
| `output_dir_base` | `'simulation_uncertainty_test/results'` | 输出根目录（相对项目根）。 |
| `save_per_frame_csv` | `true` | 是否输出每帧详细 CSV（9×100 ≈ 900 行）。 |

### 4.6 可视化开关

`plot_error_bar` / `plot_sigma_compare` / `plot_heatmap` / `plot_boxplot` /
`plot_scatter_cloud` / `plot_convergence` / `export_md_table` 全为 logical，
默认全开。`show_figs` 控制是否弹窗（默认 `false`，仅写 PNG）。
`scatter_z_list_mm` 指定散点云图要画的 z 子集（默认 `[-2, -1, 0, 1, 2]`）。

---

## 5. 运行方法

### 5.1 默认配置一键运行

```matlab
% 在 MATLAB 控制台, cd 到项目根目录后:
[stats_table, all_frame_sets, output_dir] = run_uncertainty_test();
```

模块会自行 `addpath` 项目 `cfg/`、`src/` 与本模块的 `core/`、`viz/`。
默认 9 z × 100 帧 ≈ **900 次仿真+拟合**，估算 30–60 min（与机器/MATLAB 版本相关）。

### 5.2 覆盖部分参数（不改 config_test.m）

```matlab
override = struct();
override.z_list_mm     = [-1.5, 0, 1.5];     % 只跑 3 档
override.N_frames_list = [10, 50];           % 只跑 2 个 N
override.enable_tier2  = false;              % 测纯 Tier-1
run_uncertainty_test(override);
```

### 5.3 仅复现统计 / 重画图（不重新仿真）

直接 `load('results/<ts>/raw_results.mat')` 拿到 `all_frame_sets, stats_table`
后调用 `viz/` 下任意绘图函数即可。

---

## 6. 输出结果说明

每次运行在 `results/<时间戳>/` 下产出：

### 6.1 数据文件

| 文件 | 内容 |
|---|---|
| `raw_results.mat` | `all_frame_sets`（每个 z 全部帧的拟合结果）+ `stats_table` + cfg/test_cfg 快照 |
| `stats_table.csv` | 主统计表，**每行 = 一个 (z, N) 条件**，19 列 |
| `stats_table.md` | 关键 9 列的 Markdown 表格，便于贴报告 |
| `per_frame_table.csv` | 每帧详情（z, frame_id, u_c, v_c, σ, qc, n_rings, ...） |
| `run_log.txt` | 运行参数 + 耗时 + 各 z 摘要 |

### 6.2 stats_table.csv 字段

| 字段 | 单位 | 含义 |
|---|---|---|
| `z_mm` | mm | 离焦量 |
| `N_frames` | — | 该行对应的帧数子集 |
| `N_kept` | — | 该子集中 qc_pass=true 的帧数 |
| `bias_u_pix / bias_v_pix` | pix | `mean(u_c_fit − u_true)`，系统偏差 |
| `rms_error_u_pix / rms_error_v_pix` | pix | `sqrt(mean(err²))`，综合精度 |
| `max_abs_err_u_pix / max_abs_err_v_pix` | pix | 最坏单帧绝对误差 |
| `sigma_fit_u_pix / sigma_fit_v_pix` | pix | 算法自报 σ 的 RMS（内禀不确定度） |
| `sigma_repeat_u_pix / sigma_repeat_v_pix` | pix | 帧间 std（外部观测散布） |
| `sigma_mean_u_pix / sigma_mean_v_pix` | pix | `σ_repeat / √N_kept`，均值不确定度 |
| `N_required_u / N_required_v` | 帧 | ⌈(s/criterion)²⌉，满足 σ_mean ≤ `criterion_sigma_mean_pix` 所需的最小帧数 |
| `N_required_max` | 帧 | `max(N_required_u, N_required_v)`，按 u/v 较差者取上界 |
| `criterion_pass` | bool | 当前 (z, N) 是否已满足 σ_mean ≤ `criterion` |
| `qc_pass_rate` | — | N_kept / N |
| `tier2_trigger_rate` | — | qc_reason=='ok_degraded_R7_only' 占比 |
| `n_rings_mean` | — | 平均检出环数（所有帧，不过滤） |
| `psf_sigma_pix` | pix | 该 z 下 σ_PSF（由 `compute_psf_sigma`） |

---

## 7. 图表解释

### 图 1 — `fig_error_bar_vs_z.png`（误差棒图）
- 上 u / 下 v；x = z_mm，y = `rms_error_*_pix`（**log 标度**）。
- 不同 N 用不同颜色折线；误差棒上沿 = `max_abs_err`（最坏帧）。
- 灰色横虚线标 V0/V1/V2/V3 精度目标（0.005/0.02/0.03/0.10 pix）。
- **读法**：曲线越靠下越好；高 N 线低于低 N 线表示帧数有收益。

### 图 2 — `fig_sigma_comparison.png`（σ_fit vs σ_repeat）
- 2 × n_N 子图（上 u 下 v，每列一个 N）。
- 同图叠 σ_fit（实线，算法自报）和 σ_repeat（虚线，实际散布）。
- **读法**：两线重合 ≈ 算法 σ 估计准确；σ_fit ≪ σ_repeat ⇒ 算法**低估**了真实不确定度；σ_fit ≫ σ_repeat ⇒ 算法 σ 偏保守。

### 图 3 — `fig_heatmaps.png`（6-panel 热力图）
- 行 = z（从负到正），列 = N（从小到大），色阶 = 指标值，**格内标数值**。
- 6 块：`rms_err_u` / `σ_repeat_u` / `QC pass`；`rms_err_v` / `σ_repeat_v` / `Tier-2 rate`。
- **读法**：截图直接进报告封面；对角线/区域颜色变化反映 (z, N) 联合趋势。

### 图 4 — `fig_boxplot.png`（误差箱线图）
- 上 u / 下 v；x 轴按 (z, N) 分组排列（同 z 的 4 个 N 紧挨）。
- 箱体 Q1–Q3，须 1.5×IQR，离群点单独画点；自实现，无 Toolbox 依赖。
- **读法**：看分布尾部、是否对称、是否存在大偏差异常帧。

### 图 5 — `fig_scatter_cloud.png`（拟合中心散点云）
- 对选定的 5 个 z（默认 `[-2, -1, 0, 1, 2]`）各画一张子图。
- 每张：N_max 帧的 (u_c, v_c) 散点（QC pass 蓝点 / QC fail 灰叉）；
  红十字 = 真中心；红椭圆 = σ_fit 1σ；绿虚椭圆 = σ_repeat 1σ。
- **读法**：直观看到 σ 椭圆覆盖率、是否存在系统偏移（绿椭圆中心偏离红十字）。

### 图 6 — `fig_convergence.png`（σ_mean vs 1/√N）
- 上 u / 下 v；x = 1/√N，y = `σ_mean`；不同 z 用不同颜色。
- 每个 z 配一条同色虚线 = `σ_repeat(N_max)·(1/√N)`（理论参考）。
- **读法**：实测点贴近虚线 ⇒ 帧间独立，CLT 成立；偏离 ⇒ 有相关性，需排查。

### 图 7 — `fig_n_required.png`（N_required vs z）
- 上面板：条形图，y=N_required_max（log 标度）；蓝条 = N_required ≤ N_max（插值可信），红条 = > N_max（外推，待加大 N_max 复核）。
- 下面板：u/v 分别画折线。
- 横向虚线标 N=10/30/50/100，便于"我打算拍 30 帧，能覆盖哪些 z" 类决策。

### 报告 — `report.md`（4 节自动判定）
- **A. 5.1.5 准入判据 @ z=0**：单帧 s_u 基线 + 折算到 N=10/30/50/100 的 σ_mean + PASS/FAIL。
- **B. 每 z N_required(z) 表**：列出 s_u(z) 与所需最小帧数；若某些 z 需要超过 100 帧，自动给出"建议缩减 z 范围"提示。
- **C. V0–V3 验收级别符合性**：基于 V0-V3 验收口径 (见根目录 CONTEXT.md)，逐级 PASS/FAIL。
- **D. OVERALL**：综合判定 `PASS @ N_frame ≥ N_max_required for z ∈ [z_lo, z_hi]` 或 `FAIL / 受限`。

---

## 8. 扩展方式

1. **加新指标**：在 `compute_statistics.m` 中追加一列（确保所有 `(z, N)` 都填到），
   同步在 `export_markdown_table.m` 决定是否加入 MD 表头。
2. **加新图**：在 `viz/` 下新建 `plot_xxx.m`，在 `run_uncertainty_test.m` 增一个开关与调用。
3. **真中心改成随机抖动**：在 `simulate_frame_set.m` 内把 `u_true_pix, v_true_pix` 改为
   每帧重新采样（如 `u_true = W/2 + 0.5*randn`），同时把单帧真值存进 frame_set；
   `compute_statistics` 里改成逐帧差再聚合即可。
4. **加新条件维度**（如多个 noise 等级）：把 `test_cfg.sigma_noise_DN` 改成数组，
   外层多一重循环，stats_table 多一列 `sigma_noise_DN`；其余几乎不变。
5. **并行加速**：把 `run_uncertainty_test.m` 主循环改 `parfor`（需 Parallel
   Computing Toolbox）；注意 `seed` 必须显式独立（已经满足）。
6. **跨平台**：本模块完全使用基础 MATLAB 与 Optimization Toolbox（沿用
   `fit_A2_center` 的依赖），未引入 Statistics / Signal Processing Toolbox。

---

## 9. 注意事项与维护

- **不修改原代码**：本模块只读 `cfg_default`、`simulate_A2_patch`、
  `fit_A2_center`、`validate_cfg`、`ensure_output_dir` 等公共接口。
- **遵循硬性规则**：阈值全在 `config_test.m`，不出现魔法数；变量后缀带单位；
  显式 seed；输出目录显式 mkdir。
- **z = ±2 mm**：超出原 cfg 设计范围 (±1.5 mm)，σ_PSF 高达 ~27 pix，
  E5/E6 必粘连，Tier-1 几乎必败、Tier-2 兜底也接近能力边界。结果应理解为
  **算法极端边界压力测试**，不代表设计指标。
- **复现**：完全由 `seed_base + iz·1e5 + frame_id` 决定，相同 cfg 多次运行结果完全一致。
- **存储**：单次运行 `raw_results.mat` 量级 ~MB；`results/` 默认 gitignored。

---

## 10. 与项目其他 demo 的边界

| 现有 | 关注点 | 输出 |
|---|---|---|
| `demos/demo_fit_A2_on_synthetic` | 拟合侧自洽多档 demo | 报告各档误差/σ/n_rings |
| `demos/demo_telecentricity_0p2mrad` | 注入指定 θ 的全流程演示 | 端到端可视化 + verdict |
| `demos/run_validation_C0_C1_C4` | C0/C1/C4 远心度验证 | 单 θ 反算精度断言 |
| **本模块** | **单帧 (u, v) 拟合的不确定度/误差扫描** | (z, N) 二维统计表 + 6 图 |

本模块**不**做远心度反算、**不**调集成层 (`per_zpoint` 等)，专注于
`fit_A2_center` 单帧能力的细粒度刻画。
