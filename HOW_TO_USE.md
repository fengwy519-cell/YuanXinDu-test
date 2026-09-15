# 操作手册 (HOW_TO_USE)

本文档教你**不读源码也能跑测试、看结果、改参数、读图**。
项目全貌见 [README.md](./README.md)，计量口径见 [PROJECT_SPEC.md](./PROJECT_SPEC.md)，
代码结构见 [ARCHITECTURE.md](./ARCHITECTURE.md)。

> 假设：MATLAB R2020a+ 或 Octave 6+；已 `cd` 到本仓库根目录。
> 注：完整 legacy 流水线依赖 MATLAB 的 `optimoptions`；模板路径在 Octave
> （`pkg load image` + `cfg.template_solver='lm'`）下可完整运行。

---

## 0. 一句话理解项目

> 仿真 + 反算: 给定一个**真实远心度** (θ_x, θ_y)，仿真出 9 种 pattern 在不同 z 位置的图像 → 算法识别每张图的质心 → WLS 拟合质心随 z 的直线 → 反算斜率 → 验证 vs 真值。

9 种 pattern 是 sensor 上不同视场点的标记 (A1-A4 同心圆 / B1-B5 十字)。实测时由用户负责"视场分割"切出每个 pattern 的 ROI；仿真时本程序自己造图。

---

## 1. 快速上手 (2 个命令)

### 命令 1：跑默认端到端反算 (单 A2，约 30 秒)

```matlab
final = run_end_to_end_demo();
```

- **做了什么**：注入 θ_x=0.1 mrad，对 A2 模式跑 7 个 z × 10 帧 × 1 round 仿真+拟合+反算
- **结果在哪**：`output/e2e_demo/<时间戳>/`
- **怎么看**：
  - `report_ch.md` (中文叙述报告，含每 z 点详情 + 图表说明 + 不确定度预算)
  - `summary.json` / `summary_ch.json` (机器可读，英/中)
  - `per_pattern_A2/uz_vz.png` 看直线拟合
  - `per_pattern_A2/report_ch.md` 看 A2 单 pattern 详细报告

### 命令 2：跑 9 个 patterns (约 5-15 分钟，看机器性能)

```matlab
final = run_end_to_end_demo('output', struct( ...
    'pattern_list', {{'A1','A2','A3','A4','B1','B2','B3','B4','B5'}}));
```

- 输出在 `output/e2e_demo/<时间戳>/per_pattern_<name>/`
- 顶层 `report_ch.md` + `summary.json` / `summary_ch.json` 含 9 patterns 对比 + per-pattern QC 诊断
- 顶层 `summary_table.csv` / `summary_table.md` 是简化的数据表

## 2. 场景指南 — "我想做 X"

### "我想加 / 减一个 pattern"

改 `solve/config/cfg_default.m`：
- A 类圆环：加 `cfg.A5_R_um = [...]`（按 7 边半径数组规则，单调递增）
- B 类十字：在 `cfg.B_linewidth_um` / `cfg.B_is_double` 加新字段

或者临时跑：传 `opts.pattern_list = {'A1','A2'}` 跳过你不想跑的。

### "我想改 z 扫描范围"

改 `solve/config/cfg_default.m` 第 88 行：
```matlab
cfg.z_nominal_mm = [-1.5, -1.0, -0.5, 0, 0.5, 1.0, 1.5];  % 默认
% 改成更密：
cfg.z_nominal_mm = -1.5 : 0.25 : 1.5;   % 13 个 z 点
% 或缩小范围：
cfg.z_nominal_mm = -0.5 : 0.25 : 0.5;   % 5 个 z 点 (适合 A4/B5)
```

> 注意：`cfg.N_z_min` 控制 per_feature_round 要求的最少 z 点数 (默认 5)；`opts.N_z_min` 在 multi-pattern 流程中**默认 3** (容忍小 pattern 失败)。

### "我想增 / 减每 z 的帧数"

```matlab
% 改 cfg
cfg.N_frame = 30;

% multi-pattern 流程: 通过 opts (不改 cfg)
run_end_to_end_demo('output', struct( ...
    'pattern_list', {{'A2'}}, ...
    'N_frame', 50));
```

帧数越多 → σ_repeat 越小 → 反算精度越高，但仿真时间线性增长。

### "我想改注入的远心度真值"

```matlab
run_end_to_end_demo('output', struct( ...
    'truth', struct( ...
        'theta_x_obj_truth_mrad', 0.20, ...    % 改成 0.2 mrad
        'theta_y_obj_truth_mrad', 0.05, ...
        'stage_apparent_x_mrad',  0.00, ...
        'stage_apparent_y_mrad',  0.00)));
```

### "我想看每张帧的仿真图，不只代表帧"

默认就是 `viz_level='high'`，每个 z 都存一张。如果想省时间存少点：
```matlab
run_end_to_end_demo('output', struct( ...
    'viz_level', 'mid'));   % 只存 z_min / 0 / z_max 三张
```
或者 `'low'` 完全不存仿真图（只出统计图）。

### "我只想跑单一 (pattern, field) 看细节"

```matlab
cfg = cfg_default();
% field_uv 是 sensor 坐标 (1-based). isolated 仿真中只是 metadata, 实测时填视场分割得到的真实位置.
field_uv = struct('u_sensor_pix', cfg.sensor_center_u_pix, ...
                  'v_sensor_pix', cfg.sensor_center_v_pix, 'field_id', 5);
truth = struct('theta_x_obj_truth_mrad', 0.1, 'theta_y_obj_truth_mrad', 0);
res = run_pattern_telecentricity('B3', field_uv, truth, cfg, ...
        struct('N_frame', 30, 'verbose', true, ...
               'viz_dir', 'output/quick_B3', 'viz_level', 'high'));
% 看 res.theta_x_recovered_mrad, res.diagnostics, res.summary
```

### "我想看不同 PSF 模型 (改 NA / λ) 下算法精度怎么变"

改 `cfg.NA_obj_dimless` / `cfg.lambda_um`，重跑命令 1/2/3。

### "我想验证某个真实场景：θ=0.18 mrad，stage 漂 0.05 mrad"

```matlab
run_end_to_end_demo('output', struct( ...
    'pattern_list', {{'A2'}}, ...
    'truth', struct( ...
        'theta_x_obj_truth_mrad', 0.18, ...
        'theta_y_obj_truth_mrad', 0.00, ...
        'stage_apparent_x_mrad',  0.05, ...
        'stage_apparent_y_mrad',  0.00)));
```

---

## 3. 参数速查表

### 常改参数 (solve/config/cfg_default.m)

| 参数 | 默认 | 含义 | 调整建议 |
|---|---|---|---|
| `cfg.M_dimless` | `-1` | 远心镜筒放大率 (倒像) | 实际系统的 M 值 |
| `cfg.p_um_per_pix` | `2.5` | 像素物理大小 (μm/pix) | 实际 sensor 参数 |
| `cfg.NA_obj_dimless` | `0.068` | 物方 NA | 实际镜头 NA |
| `cfg.lambda_um` | `0.625` | 主波长 | 光源波长 |
| `cfg.z_nominal_mm` | `[-1.5..+1.5]` 步长 0.5 | z 扫描序列 | A4/B5 建议缩到 ±0.5 |
| `cfg.N_frame` | `10` | 每 z 仿真帧数 | 想要更小 σ → 增到 30/50/100 |
| `cfg.N_round` | `1` | 重复轮数 (跨 round 算 u_rep) | 默认 1；实测可设 3 看长期稳定性 |
| `cfg.N_z_min` | `5` | per_feature_round 最少 z 点 | multi-pattern 流程中由 opts.N_z_min=3 覆盖 |
| `cfg.theta_spec_mrad` | `0.2` | 远心度合格阈值 | 系统设计指标 |
| `cfg.sim_default_bg_DN` | `2500` | 仿真背景灰度 | 实际 sensor 暗值 |
| `cfg.sim_default_sigma_noise_DN` | `20` | 仿真噪声 std | 实际帧噪声 |

### multi-pattern 入口的 opts 字段

| 字段 | 默认 | 含义 |
|---|---|---|
| `opts.pattern_list` | `{'A2'}` | 要跑的 pattern 列表 |
| `opts.field_uv_map` | 九宫格占位符 | 每 pattern 的 sensor 视场点 (实测时手动指定) |
| `opts.truth` | θ_x=0.1, θ_y=0 | 共享真值 |
| `opts.viz_level` | `'high'` | 'low' (仅统计) / 'mid' (代表 3 z) / 'high' (全 z) |
| `opts.N_z_min` | `3` | per_feature_round 最少 z 点 (放宽以宽容小 pattern fail) |
| `opts.verbose` | `false` | 是否打印每 z 进度 |

### 怎么覆盖参数 (不改原文件)

```matlab
% 方法 1: 命令行传 opts
run_end_to_end_demo('output', struct('pattern_list', {{'A2','B3'}}, 'N_frame', 50));

% 方法 2: 临时改 cfg (脚本里)
cfg = cfg_default();
cfg.N_frame = 100;
cfg.z_nominal_mm = -0.5:0.25:0.5;
% ... 用 cfg 调内部函数
```

---

## 4. 图解读手册

### 顶层输出 (output/e2e_demo/`<ts>`/)

**数据文件**:

| 文件 | 内容 |
|---|---|
| `summary.json` | 英文机器可读: mode / has_truth / algorithm_qc / truth / fit / error / uncertainty / per_pattern. 适合喂 CI/Dashboard |
| `summary_ch.json` | 中文版, 字段结构同 summary.json, 加 description_ch + 中文 note |
| `report_ch.md` | 中文叙述报告: 共享真值 + 各 pattern 反算汇总表 + 图表说明 |
| `summary_table.csv` / `.md` | 简化数据表 |
| `final.mat` | 完整 final struct dump |

**图表**:

| 图 | 横轴 | 纵轴 | 怎么看 |
|---|---|---|---|
| **`summary_theta_xy.png`** | 9 patterns | θ_x / θ_y (mrad) | 各 pattern 柱顶应贴近红虚线 (truth)；偏离 = 反算 bias |
| **`summary_theta_err.png`** | 9 patterns | \|Δθ\| (mrad) | 柱越短越好；过高的 pattern 说明该 ROI / 算法不适合 |

### per-pattern 输出 (per_pattern_`<name>`/)

**数据文件**:

| 文件 | 内容 |
|---|---|
| `summary.json` / `summary_ch.json` | 该 pattern 的 truth / fit / error / uncertainty (英 + 中) |
| `report_ch.md` | 该 pattern 中文详细报告: 概述 / 注入真值 / 算法反算 / 反算误差 / 不确定度预算 / 解读 / **每 z 点质心拟合详情** / **图表说明** / 算法 QC 结论 / 未实现字段清单 |
| `res.mat` | 完整 res struct dump (含 all_fres / all_zres_last_round / diagnostics) |

#### `uz_vz.png` — 远心度反算的核心图

- 横轴：z (mm)；纵轴：拟合质心 u_c / v_c (pix)
- 蓝点：每个 z 的 mean(u_c) 跨帧均值；蓝实线：WLS 直线拟合
- **斜率 k_x pix/mm** × sens (= p/M) = **θ_x mrad**
- **怎么看**：
  - 点紧贴直线 → 反算可靠
  - 点散开或弯曲 → 噪声大 / PSF 行为非线性
  - 蓝实线斜率 ≈ truth*scale 即正确

#### `residuals.png` — 残差图

- 横轴：z；纵轴：u_c - u_WLS_predicted (pix)
- **怎么看**：
  - 散点平均贴近 0，落在 ±σ 误差棒内 → 模型合理
  - U 形 / S 形 curvature → 有未建模的非线性 (e.g. spherical aberration)
  - 某个 z 残差异常大 → 该 z 拟合不稳，应排查仿真/overlay 图

#### `budget.png` — 不确定度分解

- 横轴：不确定度源（fit / repeat / runout / dataset）
- 纵轴：方差贡献 (mrad²)
- **怎么看**：
  - `fit` 主导 → 算法本身精度限制 → 增帧数 / 改 SNR
  - `repeat` 主导 → 跨帧系统漂移 → 查 stage 稳定性
  - `runout` 主导 → stage 跟焦运动有横移 → 标定 stage
  - `dataset` 主导 → z 范围太窄，加 z 点

#### `sigma_centroid_vs_z.png` — 质心算法精度 vs z

- 横轴：z (mm)；纵轴：σ (pix, 对数)
- 三条线：σ_repeat (跨帧实测重复性) / σ_fit (算法内部 σ) / σ_gate (max, 入 WLS)
- **怎么看**：
  - σ_repeat ≈ σ_fit → 算法的 σ 估计合理
  - σ_repeat ≫ σ_fit → 算法过度自信，σ 估低了
  - σ_repeat ≪ σ_fit → 算法保守 (一般无害)
  - 大 |z| 处 σ 上翘 → PSF 糊了，特征边缘检测不稳

#### `simulation/sim_*.png` — 原仿真图

- 灰度图，无 overlay；横纵轴 pix
- **怎么看**：
  - z=0：清晰锐边 (PSF σ ≈ 0.94 pix)
  - |z|=1.5：边缘糊化 (PSF σ ≈ 20 pix)；小 pattern 可能完全融合
  - 看到环错位 / 十字残缺 → 仿真器问题

#### `overlay/ovl_*.png` — 拟合 overlay (排错首选)

- 仿真图叠加：黄虚线 = nominal 特征轮廓；绿/红十字 = 拟合中心
- **怎么看**：
  - 绿十字 = QC PASS，红十字 = QC FAIL
  - 绿十字落在轮廓中心 → 拟合正确
  - 绿十字偏离中心 (>1 pix) → 拟合有 bias
  - 红十字 + qc_reason 在标题 → 失败模式 (太少环 / 边缘未检出 / 饱和 / 背景拟合失败)

---

## 5. 跑测试 (开发用，跑前自检)

```matlab
% 全部单测 + 集成测试
results = run_all_tests();

% 只跑新加的多 pattern smoke
test_run_pattern_telecentricity();
```

---

## 6. 常见疑问

**Q: 为什么 A3/A4/B 系列在 \|z\|=1.5mm 时 fail？**
A: 默认 z 范围是为 A2 调的。小 pattern 在大 z 处 PSF σ (~20 pix) 超过最小环间距 (A4 ~1.6 pix)，边缘检测必然失败。这是物理限制，不是 bug。把 `cfg.z_nominal_mm` 缩到 ±0.5mm 就行。

**Q: 反算 θ 跟 truth 差 0.005 mrad，正常吗？**
A: 看 σ_θ。若 σ_θ ≈ 0.005 mrad，误差在 1σ 内属正常统计涨落；若 σ_θ ≪ 误差，说明有系统性 bias（看 `residuals.png` 是否弯）。

**Q: 仿真 patch 图 700×700，9 patterns × 7 z × 30 frame 占多大磁盘？**
A: viz_level='high' 时每 z 存 1 张代表帧仿真 + overlay，~150 KB/张 × 7 × 9 × 2 = ~20 MB。其他统计图小。total ~50 MB/run。

**Q: 怎么停掉跑到一半的仿真？**
A: Ctrl+C。已存的子目录可用，restart 会建新时间戳目录。

**Q: 想给真实拍摄的图喂进去算？**
A: `run_end_to_end_demo` 是仿真驱动，实测走 `solve/` 本身：
`fit_feature_center(I_DN, u_init, v_init, feature_spec, cfg, z)` 拿质心 → 自己按 z 组好
`frame_results` → `per_zpoint` → `per_feature_round` → `compute_uncertainty_raw`，
并设 `cfg.report_mode='measurement'`（首页只显 Measurement Verdict，无 truth/error）。
完整片段见 [README §5.4](./README.md)，接入流程见 [PROJECT_SPEC §8](./PROJECT_SPEC.md)。
视场分割（从全幅图切出每个 pattern 的 ROI）由使用方负责。
若要一个 `fit_image_to_theta(image_rois, z_list, ...)` 的薄封装，需另行添加。


---

## 7. 测算法精度 (三层指标 + 三场景)

> 工具: `reliability/run_precision_scan(mode, opts)` (本机 MATLAB; 走真实 simulate→fit)。
> 一次给出**三层精度**, 对应"每帧 / 每Z / 远心度"三级。

### 7.1 三层精度是什么
| 层 | 指标 | 单位 | 含义 | 来源 |
|---|---|---|---|---|
| **L1 单帧质心** | `sigma_frame` | px | 单次拍摄定心抖动 (跨帧 std) | σ_repeat·√N_eff |
| | `sigma_fit_frame` | px | 协方差派生单帧 σ (与经验值比→σ_fit 诚实度) | σ_fit·√N_eff |
| **L2 单 Z 均值** | `sigma_zmean` | px | 当前 N_frame 平均后该 z 点中心精度 | per_zpoint σ_mean_wls |
| **L3 远心度** | `sigma_theta` | mrad | 反算 θ 标准不确定度 (k=1) | \|sens\|·u_kx |
| | `U_k2` | mrad | k=2 扩展不确定度 (含 stage/rep) | compute_uncertainty_raw |
| | `bias_theta` | mrad | 准确度 = θ̂ − θ_true (见 7.2) | |

三层串联: L1 ──÷√N_eff──► L2 ──WLS(÷√Szz)──► L3。

### 7.2 "伪斜率"在非零远心度下怎么算
零远心度 sweep 是特例 (注入 θ=0, 任何非零 θ̂ 即伪斜率)。一般情形:
**伪斜率 = bias = θ̂ − θ_true** —— 注入已知 θ_true, 测 θ̂, 相减得算法系统偏置。
`run_precision_scan` 的 `bias_theta` 就是这么算 (`opts.truth_theta_x_mrad` 设真值; 默认 0 → bias 即 θ̂)。
故"零远心度 QC"只是 bias 检测在 θ_true=0 的最干净探针 (无信号可减)。

### 7.3 三个场景
**① 精度 vs 离焦 z**:
```matlab
out = run_precision_scan('z', struct('pattern','A2'));
```
出 `out.per_z`(每 z 的 σ_frame/σ_zmean) + `out.vs_range`(σ_θ vs 对称半幅 |z|≤Z) + `out.recommend_abs_z_mm`。
> **z 范围怎么定 (依据)**: σ_θ ≈ \|sens\|·σ_zmean/√Szz, Szz=Σ(z−z̄)²。加大范围→√Szz 增(杠杆变长,利),
> 但大|z| PSF 模糊使 σ_zmean 上升(害)。二者权衡有最优半幅 —— `out.vs_range` 的 σ_θ(Z) 曲线最低点。
> 经验: A1/A2 大特征可用满 ±1.5mm; A3/B 小特征最优在 ±0.5–1.0mm。

**② 精度 vs pattern** (相同条件谁最准):
```matlab
out = run_precision_scan('pattern', struct('patterns', {{'A1','A2','A3','B3'}}));
```
按 pattern 列 L1/L2(@z≈0)+L3。σ_θ 最小者最准 (一般大特征优于小特征)。

**③ 精度 vs 噪声/帧数** (要多少帧把 U 压到目标):
```matlab
out = run_precision_scan('nframe', struct('pattern','A2','nframe_list',[5 10 20 50 100]));
out.N_required   % U_k2 ≤ 目标(默认 0.05 mrad k=2) 的最小帧数; 改 opts.sigma_noise_DN 看不同噪声
```
依据: U ∝ 1/√N (噪声主导段), 直到 σ_fit 底 / pixel-locking 系统项接管 → 再加帧无益。

### 7.4 配套工具
- 快速可视化单点: `run_end_to_end_demo()` (注入 0.10, 出 report_ch.md + 图)。
- 严格跨相位精度 + U 诚实性: `run_nominal_validation('small')` (4500 fits, MATLAB+parfor)。
- 零远心度伪斜率 QC: `run_zero_telecentric_bias_sweep(cfg_default(), struct('verbose',true))`。
- 准确度 (增益 / bias): `run_precision_scan('theta', struct('pattern','A2'))`。
- 噪声鲁棒性: `run_precision_scan('noise', struct('pattern','A2'))`。
- fig5/fig6 两项表征的多-seed 与扩展 z 口径: `run_figure_refresh()`。

### 7.5 legacy vs 模板法 (估计器静态选定, 无自动回退)
估计器由 `cfg.estimator_mode` **静态**选定, **不会** "legacy 某帧失败就自动切模板法":
- `'legacy'`(默认): 只跑边缘法; 某 z 失败 → 该 z 丢弃。
- `'template_primary'` + `cfg.template_primary_patterns={...}`: 指定 pattern **整体**用模板法。

同条件并排对比两个估计器 (一键):
```matlab
out = run_precision_compare('pattern', struct('patterns',{{'A1','A2','A3','B3'}}));
```
典型: 大特征 (A1/A2) 两者都准; 小特征/大离焦 (A3/B3 @ ±1.5) 常见 **legacy 失败(qc=0)、模板法存活**。
> **选估计器时注意**: 上面比的是 θ=0 处的 U。能否测量取决于**非零 θ 的增益** ——
> legacy (A1/A2) gain≈1 已验证; 模板法在规格量级位移 (0.20 mrad = 0.12 px) 下增益不足,
> A3 经 coarse→fine 初值播种到 gain≈0.85, A4/B5 无 legacy 种子时增益仍不足。
> 详见 [results/SIMULATION_RESULTS.md §2](./results/SIMULATION_RESULTS.md)。
> 注: A1/A3 大窗口 + 模板法在 ±1.5 较慢, 首跑建议先窄 z (如 ±0.5) 或单 pattern。
> 若需要"per-(pattern,z) legacy 失败自动回退模板法", 那是一个**新功能**(需统一两估计器的 U 口径), 目前未实现。

### 7.6 过夜表征套件 (一键全跑)
把上面所有精度/可信度测试一次跑完 (每步 try/catch + 增量落盘 + diary 日志):
```matlab
run_characterization_suite();                      % 全套 (~2–5h, 含 4500-fit MC)
run_characterization_suite(struct('skip_nominal',true));  % 跳过最重的 MC (~省 1h)
run_characterization_suite(struct('quick',true));         % 快速版 (窄 z, 无 nominal)
```
结果在 `output/characterization/<时间戳>/`: `diary.txt`(全日志) · `results.mat`(各步输出, 增量保存) · `summary.txt`(状态/用时汇总)。
