# LS 双远心镜筒远心度测试 — 仿真与反算工具集

**第二批实测报告**　[写作入口与审核结论](measurement/REPORT_HANDOFF.md) · [实测结果与图表](measurement/ESF_RESULTS.md) · [数据表](measurement/report_data/)。七视场 ESF 流程使用菜单 12、13。

**第二批实测 · V0.9.10**　[全场远心度与不确定度报告](measurement/ESF_RESULTS.md) · [ESF 定位原理](measurement/ESF_METHOD.md) · [开发日志](measurement/DEVELOPMENT_LOG.md)。选择菜单 13，读取菜单 12 生成的 `locator.mat`，输出可打印的独立 HTML 报告。

**相机法实测入口**　从 MATLAB 仓库根目录运行 `session = run_telecentricity_measurement();`，参见[实测使用指南](measurement/HOW_TO_USE.md)。菜单 9 的计算原理、图解与验证步骤见[全视场相对远心度测量不确定度报告](measurement/UNCERTAINTY_REPORT.md)。下述规格属于原仿真项目。

> 判定一只 LS 双远心镜筒的远心度 θ 是否 ≤ **0.20 mrad**，并给出可信的扩展不确定度 U(θ) ≤ **0.05 mrad (k=2)**。
> MATLAB R2020a+ / GNU Octave 6+，无需 Statistics / Signal Toolbox。

---

## 1. 项目背景与目标

双远心镜筒要求主光线在物方与像方都平行于光轴。装配公差会留下主光线残余倾角 **θ（远心度）**，
它会以"随离焦变化的系统性测量偏差"污染下游全部视觉测量，因此必须被测量并验证落在规格内。

**被测对象与规格**

| 项 | 值 |
|---|---|
| 规格 | θ ≤ **0.20 mrad**；扩展不确定度 U(θ) ≤ **0.05 mrad (k=2)** |
| 光学 | M = −1（\|M\|=1 倒像），NA_obj = NA_img = 0.068，λ = 0.625 μm |
| 相机 | GMAX0505，5120×5120，pixel pitch p = 2.5 μm，12-bit（0–4095 DN） |
| 靶标 | LBTEK RTS3Ee-P 反色标定板（亮场 + 暗特征），9 图案按 1 mm 间距九宫格排列 |
| 图案 | A1–A4 七环同心圆（半径比 2:1:0.5:0.25）；B1/B2/B4/B5 双线十字、B3 单线十字（线宽 6.25–100 μm） |
| 扫描 | 离焦 z = [−1.5 … +1.5] mm 共 7 点 · 每 z 10 帧 · 噪声 20 DN |

**问题的难度**：在 \|M\|=1、p=2.5 μm 条件下，0.20 mrad 的远心度在 ±1.5 mm 的全程扫描中
**只产生约 0.12 像素的质心位移**。待测信号本身是亚像素乃至亚十分之一像素量级，质心算法的
亚像素偏置、噪声散布与系统误差都可能与信号同量级。

**项目要解决的问题**：实测时**没有真值** —— 拿到一只未知镜筒，算法报出 θ̂ 与 U(θ)，无从直接
判断 θ̂ 准不准、U(θ) 诚不诚实。本工具集因此在**已知真值的仿真条件下建立并验证**一条
"图像 → 质心 → 斜率 → θ̂ ± U → 判定"的反算与不确定度链路，使得：

1. 算法被证明**无偏**（真值为零不伪造远心度；真值非零能线性恢复）；
2. 报告的 **U(θ) 被证明诚实**（仿真实测散布被 U 正确覆盖）；
3. 理想模型达不到的系统分量（σ_model）被显式量化并回填预算；
4. 标定出**哪些图案在哪些离焦下可用**。

这套"算法 QC"一旦在仿真中建立，其诚实度即可迁移到实测：实测走同一套 `solve/` 链路，
报告的 U(θ) 由仿真标定背书。

> **语义分界**：仿真阶段产生的 PASS/FAIL 是**算法 QC**；实测的 PASS/FAIL 才是**测量判定**。
> 二者由 `cfg.report_mode`（`'simulation'` / `'measurement'`）分别呈现。

---

## 2. 核心方法与系统架构

### 2.1 测量原理：离焦-质心斜率

![算法框架](results/figs/arch_algo.png)

远心度误差使像点质心随离焦 z **线性平移**。沿对称 z 序列逐点测质心，对 c(z) 做加权最小二乘
直线拟合，由斜率反算 θ：

```
k_x = du/dz  [pix/mm]          θ_x = sens · k_x  [mrad]
sens = p/M（物方） 或 p（像方）;  |M|=1 → |sens| = 2.5   （量纲恒等式 1 μm/mm ≡ 1 mrad）
θ = √(θ_x² + θ_y²)
```

判定采用 **ISO 14253-1 护带**：仅当 `θ̂ + U(θ) ≤ θ_spec` 才判 PASS，把测量不确定度的代价计入合格判定。

**一条决定性的结构事实**：PSF 模型取 \|z\|，因而**对 z 严格偶对称**。最小二乘斜率正比于
`Σ z·b(z) / Σ z²`，偶函数 b(z) 与奇因子 z 的乘积在对称区间求和为零 —— **任何偶对称于 z 的
质心偏置对 θ 斜率的贡献精确为零**。θ 只对**奇对称于 z** 的质心运动敏感。这条性质贯穿全项目：
它把一大类亚像素偏置在结构上隔离在 θ 之外，也把注意力正确地聚焦到真正能伪造远心度的奇对称源上。

### 2.2 三层代码架构

![三层架构](results/figs/arch_layers.png)

| 层 | 职责 | 依赖 |
|---|---|---|
| **`solve/`** | 解算核心：图像 → θ̂ ± U → 判定 | **不向外依赖**（依赖闭包已校验，可整体拷出独立使用） |
| `simulate/` | 前向仿真：已知真值 → 含噪 12-bit 图像 | 依赖 `solve/` |
| `reliability/` | 可信度验证：MC / 精度扫描 / 机理探针 | 依赖 `solve/` + `simulate/` |

`solve/` 的可独立打包性由 `test_solve_standalone` 守护 —— 这让仿真验证过的链路能以最小代价迁移到实测环境。

### 2.3 两条单帧质心估计路径

![legacy 边缘法与 PSF 模板法](results/figs/method_legacy_vs_template.png)

| | **legacy 边缘法**（默认） | **PSF 模板前向模型法** |
|---|---|---|
| 入口 | `fit_feature_center` → `fit_concentric_center` / `fit_crosshair_center` | `fit_template_center` |
| 做法 | 拟合背景平面 → 720 方向径向梯度峰 + 抛物线亚像素细化 → LM 同时拟合圆心与径向标度；3σ 稳健剔除 + QR 协方差 | 不做边缘检测，直接拟合整体灰度：`I = b0 + bu·Δu + bv·Δv − a·T(u_c,v_c)`，`T` = mask ⊗ PSF |
| 参数分离 | — | **变量投影 (VarPro)**：非线性参数只有中心 (u_c,v_c)，线性 nuisance `[b0,bu,bv,a]` 内层 QR 投影消去 |
| 不确定度 | 雅可比 → 2×2 中心协方差 | Fisher 信息 Schur 补 → 2×2 中心协方差 → `σ_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)` |
| 适用域 | 边缘可分辨的图案与离焦（大特征全程、小特征窄 z） | 大离焦 / 小特征（PSF 抹平高频边缘后仍能出数） |
| 边界 | σ_PSF 远超最小环间距/线宽时边缘检测失效 | 小亚像素位移下增益不足（见 §7 限制条件） |

启用方式由 `cfg.estimator_mode` **静态**选定（`'legacy'` / `'template_shadow'` / `'template_primary'` + 白名单），
不存在"某帧失败自动切换估计器"的行为。

模板法的中心优化器采用 **coarse→fine 初值策略**：在 `template_primary` 模式下 legacy 拟合先行，
其亚像素质心直接作为模板优化器的初值播种（`cfg.template_seed_from_legacy = true`），再由手写 LM
（`cfg.template_solver = 'lm'`，不依赖 Optimization Toolbox）精修。这使模板拟合从一个已在真极小
附近的亚像素初值出发，而不是从整数像素栅格出发。

### 2.4 反演罪防护

仿真器 `simulate_feature_patch`（10× 过采样解析渲染 → 高斯 PSF → 10×10 盒平均降采样 → 背景 + 噪声 → 12-bit 量化）
与模板拟合的前向模型 `render_template_patch`（4× 抗锯齿 + 直接二维卷积）**走有意不同的离散化路径**。
这一失配确保仿真验证暴露的是算法对真实成像离散结构的鲁棒性，而非自证其能。

### 2.5 PSF 模型

`compute_psf_sigma`：几何离焦圆盘与 Airy 衍射的正交合成。
`σ_geo = 0.5 · NA·|z|·1000 μm`（均匀圆盘单轴二阶矩 R²/4 → σ = R/2），
`σ_Airy = 0.42 · 0.61λ/NA`（峰值匹配的工程近似），`σ_psf = √(σ_geo² + σ_Airy²)`。
量级：z=0 约 0.94 pix，z=±0.5 约 6.9 pix，z=±1.5 约 20.4 pix。

---

## 3. 执行流程

![端到端工作流](results/figs/arch_workflow.png)

### 3.1 交付链（`solve/`，实测与仿真共用）

```
单帧   图像 I_DN  ──fit_feature_center / fit_template_center──►  (u_c, v_c) ± σ_fit
单 z   N 帧 ──per_zpoint──►  u_mean ± σ_mean_wls
         σ_repeat = std(帧)/√N_eff            (Type A, 经验帧散布)
         σ_fit    = RMS(per-frame σ)/√N_eff   (协方差派生)
         σ_mean_wls = max(σ_repeat, σ_fit)    (cfg.sigma_mean_combine_str = 'max', 保守)
         N_eff    = N·(1−|ρ₁|)/(1+|ρ₁|)       (AR(1) 帧间相关修正)
跨 z   ──per_feature_round──►  WLS 直线 u(z)=b+k·z  →  k̂ ± u(k̂)
         u(k̂) = WLS_SE(σ_mean_wls) × √max(1, chi2_red)     (external scatter scaling)
θ      θ̂ = sens·k̂ ,  u(θ) = |sens|·u(k̂)
预算   ──compute_uncertainty_raw──►  u²(θ) = u²_alg + u²_stage + u²_rep   (RSS)
         U(θ)_k2 = 2·√u²(θ)
判定   ──global_synth──►──combine_object_image_verdict──►  θ̂ + U ≤ θ_spec ? PASS : FAIL
```

**外散布缩放**是整条链路诚实性的关键机制：当未建模偏置进入跨 z 残差使 `chi2_red` 增大时，
`√max(1, chi2_red)` 自动放大 u(k̂)，把该偏置吸收进报告的不确定度；拟合优度好时不缩小（取 max）。

### 3.2 仿真流程（`simulate/`）

`run_pattern_telecentricity` 编排 `round × z × frame` 三重循环：注入 truth.θ → 逐 z 算真中心 →
`simulate_feature_patch` 生成含噪帧 → 解算链 → `attach_truth_snapshot` / alias 注入 → 报告与 summary.json。

### 3.3 可信度验证（`reliability/`）

| 腿 | 脚本 | 验什么 |
|---|---|---|
| ① nominal MC | `run_nominal_validation` → `validate_nominal_deliverable` | θ=0 下交付物自报 U(θ) 是否覆盖真实跨相位散布（κ_θ_real ≤ 1） |
| ② 精度扫描 | `run_precision_scan`（`z` / `pattern` / `nframe` / `noise` / `theta`） | 三级精度：单帧 σ(px) → 单 Z 均值 σ(px) → σ_θ / U / bias(mrad) |
| ③ 机理探针 | `reliability/probes/` | 定位失效本质（亚像素锁定、抗锯齿失配、相位系统性、bootstrap σ） |
| ④ 成套实验 | `run_characterization_suite` / `run_sim_gap_suite` | 一键过夜跑全部表征 |

三个**非冗余**判据构成 nominal 验收：

- **(V1) 无偏性**：truth=0 时 `mean_m(θ̂_m)` 应在抽样误差内为零。
- **(V2) U(θ) 诚实性（核心）**：`κ_θ_real = std_m(θ̂_m) / mean_m(U_m)`，分子是跨测量实测散布、
  分母是**交付物自己报告的 U** —— 两者来源独立，不被构造成 1，因而**非同义反复**。
  κ<1 表示诚实保守；κ>1 表示低估，需补 Type-B σ_model。
- **(V3) 绝对预算**：含 stage / rep / model 全项的 `U_k2` 分位数 ≤ U_target = 0.05。
  nominal 阶段的必要条件 `u_alg ≤ u_target = U_target/2` 由 GUM/ISO 严格导出，无需人为拍阈值。

---

## 4. 当前关键结果

> 条件：z = ±1.5 mm（7 点）· 每 z 10 帧 · 噪声 20 DN · object 侧 · U 目标 0.05 mrad (k=2)。
> 数据来自 `run_precision_scan` / `run_nominal_validation` / `probe_template_pixel_locking` 的
> MATLAB 实跑；图由 `python3 reliability/viz/report_figs.py` 生成。

### 4.1 图案能力总表

![能力总表](results/figs/fig7.png)

| Pattern | 推荐估计器 | U(θ) k=2 | MC 良率 | 非零 θ 恢复 | 判定 |
|---|---|---|---|---|---|
| **A2** | legacy | **0.025** | — | 0.20 → 0.205，gain ≈ 1 | ★ 已验证（最佳路径） |
| **A1** | legacy | 0.034 | — | 0.20 → 0.208，gain ≈ 1 | 已验证 |
| A3 | 模板 | 0.036 | 100% | 0.20 → 0.182，gain ≈ 0.85 | △ 可测，残 ~15% 尺度偏 |
| A4 | 模板 | 0.039 | 47% | 增益不足（无 legacy 种子，机理推定） | × 不作测量用 |
| B5 | 模板 | 0.047 | — | 增益不足（无 legacy 种子，机理推定） | × 不作测量用 |
| B3 | 模板 | 0.167 | 80% | — | × U 超目标 |
| B1 / B2 / B4 | — | — | — | — | × ±1.5 mm 下无有效拟合 |

B2(12.5 μm) / B4(25 μm) 双线在 ±1.5 mm 下两种估计器 qc 均为 0；仅 B5(100 μm) 出数。
可用线宽阈值落在 25–100 μm 之间。A4 是最小、最噪、最 marginal 的图案，已在
`cfg.acceptance_reject_patterns` 中标为 Reject。

### 4.2 θ-恢复（准确度）与模板法的增益特性

![θ恢复与亚像素锁定](results/figs/fig8_theta恢复_legacy_vs_模板.png)

**A2 legacy 全流水线 θ-恢复（10 帧/z，full WLS）**：线性、无偏、直至规格点。

| 注入 θ (mrad) | 0.00 | 0.05 | 0.10 | 0.15 | 0.20 |
|---|---|---|---|---|---|
| A2 legacy θ̂ | 0.0018 | 0.0462 | 0.0984 | 0.1483 | **0.2050** |
| bias | +0.0018 | −0.0038 | −0.0016 | −0.0017 | +0.0050 |

全程 \|bias\| < 0.006 mrad。

**模板法的增益随质心位移变化**（隔离单帧探针，A3）：

| 注入 θ (mrad) | 0.20 | 0.50 | 1.00 | 2.00 |
|---|---|---|---|---|
| 最大位移 (px) | 0.12 | 0.30 | 0.60 | 1.20 |
| 增益 θ̂/θ | 0.70 | 0.85 | 0.85 | 0.93 |

增益随位移增大升向 1：**小亚像素位移会被拟合内核拉向整数像素栅格**（亚像素锁定）。
规格点 0.20 mrad 仅对应 0.12 px 位移，正落在这一区间。真极小本身可复现且就在真值处
（初值置于真中心时两种求解器均得 gain ≈ 1.00），因此 coarse→fine 初值播种（§2.3）把
A3 的全流水线增益带到 **0.85（0.20 → 0.182）**。A4/B5 上 legacy 不出心、无可用种子，
其模板拟合仍自整数像素初值出发，按同一机理推定增益不足；**该推定尚待各自的 θ-恢复扫描直接确认**
（见 [results/SIMULATION_RESULTS.md §10](./results/SIMULATION_RESULTS.md)）。

### 4.3 不确定度诚实性（4500-fit Monte-Carlo，θ=0）

![U 诚实性](results/figs/fig4.png)

真实交付物链路 per-phase 跑出的 `κ_θ_real = std(θ̂)/mean(U)` **全部 < 1**（两个统计口径分别为
0.46–0.73 与 0.25–0.68，见 [results/SIMULATION_RESULTS.md §3](./results/SIMULATION_RESULTS.md)）：
**交付物报告的 U(θ) 比真实跨相位散布还大，诚实偏保守、不低估**。
机制是跨相位的亚像素偶偏置进入跨 z 残差，使 chi2_red 显著大于 1，经 √chi2_red 外缩放
自动放大 u(k̂)。良率：A3 100% / B3 80% / A4 47%。

> **结论边界**：κ_θ_real 只保证 **θ=0 处 U 的诚实性**；非零 θ 的反算准确度由 §4.2 的 θ-恢复扫描保证。

### 4.4 噪声鲁棒性与帧数收敛（A2 legacy）

![噪声鲁棒性](results/figs/fig9_噪声鲁棒性.png)
![帧数收敛](results/figs/fig3.png)

| σ_noise (DN) | 5 | 10 | 20 | 40 | 80 |
|---|---|---|---|---|---|
| A2 legacy U | 0.022 | 0.022 | 0.025 | 边缘检测失效 | 边缘检测失效 |
| A3 模板 U | 0.046 | 0.032 | 0.033 | 0.033 | 0.041 |

A2 实测须把噪声控制在 **≲ 30 DN**。σ_θ ∝ 1/√N，A2 仅 **5 帧**即可把 U 压到 0.05 以下；
增加帧数只降随机分量，降不了系统偏置。

### 4.5 单帧定心精度与 z 范围

![单帧定心精度](results/figs/fig5.png)
![z 范围权衡](results/figs/fig6.png)

z=0 处 A1/A2/A3 的单帧定心精度均 < 0.01 px（σ_frame 为跨帧经验 std，σ_zmean 为链路保守上报的
单 Z 均值 σ，两者口径不同，不作直接大小比较；"帧数越多越准"的正确对照见 §4.4 的 σ_θ vs N_frame）。
σ_θ ≈ \|sens\|·σ_zmean/√Szz：扩大 z 范围增大杠杆 √Szz（利），同时大 \|z\| 的 PSF 模糊抬高 σ_zmean（害），
二者权衡下 A1/A2 可用满 ±1.5 mm，A3/B 类小特征最优半幅在 ±0.5–1.0 mm。
`reliability/run_figure_refresh.m` 提供这两项表征的重跑口径（多 seed 平均 σ_zmean(z)、
扩展到 ±2.0 mm 的 σ_θ vs 半幅、σ_θ 与 θ 无关的核验），其输出可直接粘回 `report_figs.py` 的 DATA 区。

### 4.6 模型失配 σ_model

由 §2.1 的偶对称论证，θ 只对奇对称于 z 的质心运动敏感。stress 探针（扰动只注入仿真器、
对拟合保密）据此把扰动分三层：

| 层 | 扰动 | θ 的 σ_model |
|---|---|---|
| 结构零 | 靶标对称线缝公差、z 标度误差 | **精确 0**（探针实测 0.00000） |
| 偶-破对称 | 纯轴向 z-offset、z-jitter | 相位平均后 ≈ 0 |
| 奇源 | **台架横向跳动 runout**、彗差等奇像差 | **sens · 幅值**（唯一一阶驱动） |

框架校验：注入 runout = 1.0 pix/mm，探针以正确灵敏度检出 2.525 ≈ sens·1.0 = 2.5（1% 内）。

在本测量装置规格下（对称靶标、Z 定位 ±10 μm 为纯轴向、台架远心洁净即 runout = 0）：
**θ 的 σ_model ≈ 0，可忽略**，不确定度预算由已验证诚实的 Type-A 统计项主导。
详见 [SIGMA_MODEL.md](./SIGMA_MODEL.md)。

> **挂钩假定**：runout = 0 是**显式记录的假定，不是实测值**。传递函数
> `θ_runout[mrad] ≈ runout[μm/mm 对焦行程]`；一旦实测给出非零 runout，直接代入预算即可
> （框架已就绪：`job.stress.runout_*`）。

---

## 5. 使用方法

### 5.1 30 秒上手

MATLAB R2020a+，`cd` 到项目根目录：

```matlab
code_test()              % 19 项核心回归 (< 5 分钟)
run_end_to_end_demo()    % 注入 θ_x=0.10 mrad, 跑 A2 全流程, ~2 分钟
```

跑完看 `output/e2e_demo/<时间戳>/per_pattern_A2/report_ch.md` —— 中文报告含每 z 点拟合详情、
图表说明、不确定度预算与算法 QC 结论。

### 5.2 常用命令

```matlab
% --- 测试 ---
code_test()              % 核心回归 19 项, < 5 分钟
run_all_tests()          % 全量 (含 tests/_legacy/), < 10 分钟
test_no_inv_usage()      % 静态检查: 全仓禁 inv()

% --- 端到端仿真 ---
run_end_to_end_demo()                                   % 默认 A2
run_end_to_end_demo('output', struct('pattern_list', ...
    {{'A1','A2','A3','A4','B1','B2','B3','B4','B5'}}))  % 9 patterns

% --- 精度表征 ---
run_precision_scan('z',      struct('pattern','A2'))    % 三级精度 vs 离焦 + 最优 z 半幅
run_precision_scan('nframe', struct('pattern','A2'))    % 要多少帧把 U 压到目标
run_precision_scan('noise',  struct('pattern','A2'))    % 噪声鲁棒性 / 达标边界
run_precision_scan('theta',  struct('pattern','A2', ...
    'theta_list',[0 0.05 0.10 0.15 0.20]))              % θ-恢复 (gain / bias)
run_precision_compare('pattern', struct('patterns',{{'A1','A2','A3','B3'}}))  % 两估计器并排
run_figure_refresh()                                    % 帧数收敛 / σ_zmean(z) / z 半幅 重跑口径

% --- 可信度验收 (重负载, MATLAB + parfor) ---
run_nominal_validation('small')                         % 4500 fits, 核 κ_θ_real ≤ 1
run_zero_telecentric_bias_sweep(cfg_default(), struct('verbose',true))  % 零远心度 QC
run_characterization_suite()                            % 过夜全套 (~2–5 h)

% --- 出图 ---
% python3 reliability/viz/report_figs.py    % 结果图 fig1–fig9
% python3 reliability/viz/arch_figs.py      % 架构图
% python3 reliability/viz/method_figs.py    % 两估计器对比图
```

### 5.3 用模板估计器跑指定图案

```matlab
cfg = cfg_default();
cfg.estimator_mode           = 'template_primary';
cfg.template_primary_patterns = {'A3'};
run_precision_scan('theta', struct('pattern','A3','cfg',cfg, ...
    'theta_list',[0 0.05 0.10 0.15 0.20],'verbose',true));
```

### 5.4 接入实测图像

`solve/` 不依赖 `simulate/` 与 `reliability/`，可整体拷出：

```matlab
addpath(genpath('solve'));
cfg  = cfg_default();
cfg.report_mode = 'measurement';           % 首页只显 Measurement Verdict, 无 truth/error
spec = build_feature_spec('A2', cfg);

fr   = fit_feature_center(I_DN, u0, v0, spec, cfg, z_mm);   % 单帧: 实测 ROI + 初值 + 离焦
zres = per_zpoint(frame_results, cfg);                      % 每 z 的 N 帧 → 均值 ± 四类 σ
fres = per_feature_round(zres_array, 'object', cfg);        % 跨 z WLS → k̂ → θ̂
U    = compute_uncertainty_raw(fres, cfg);                  % k=2 预算
```

视场分割（从全幅图切出每个 pattern 的 ROI）由使用方负责，`field_uv` 填分割得到的真实 sensor 位置。
更多操作场景见 [HOW_TO_USE.md](./HOW_TO_USE.md)。

---

## 6. 项目结构

```
.
├── solve/                  ★ 解算核心 (不向外依赖, 可独立打包; 见 solve/README.md)
│   ├── config/                cfg_default (唯一阈值来源) + validate_cfg / validate_pipeline_config
│   ├── geometry/              build_feature_spec · compute_psf_sigma · compute_feature_window_pix
│   ├── single_frame/          legacy 边缘法 + PSF 模板法 (varpro / Schur 协方差 / 手写 LM)
│   ├── per_z/                 per_zpoint (N 帧 → 均值 ± 四类 σ + N_eff)
│   ├── telecentricity/        per_feature_round (WLS) → compute_uncertainty_raw → global_synth
│   │                          → combine_object_image_verdict (ISO 14253 护带)
│   └── viz/  utils/
├── simulate/               仿真层 (依赖 solve/)
│   ├── core/                  simulate_feature_patch · render_* · apply_PSF · 噪声/量化 · build_stress_params
│   ├── drivers/               run_pattern_telecentricity · lookup_pattern_z_acceptance
│   ├── glue/                  truth / alias 注入 · attach_template_shadow_fit (估计器切换)
│   └── report/  viz/  octave_compat/
├── reliability/            可信度层 (依赖 solve/ + simulate/)
│   ├── mc/                    MC harness · validate_nominal_deliverable · run_sigma_model_probe
│   ├── probes/                机理探针 (pixel_locking / aa / phase / bootstrap / inverse_crime)
│   ├── viz/                   report_figs.py · arch_figs.py · method_figs.py
│   └── run_precision_scan · run_precision_compare · run_precision_repeat · run_nominal_validation
│       run_zero_telecentric_bias_sweep · run_characterization_suite · run_sim_gap_suite · run_figure_refresh
├── tests/                  单元 / 集成 / 回归 (见 tests/README.md)
├── demos/                  可运行 demo (run_end_to_end_demo 等)
├── results/                仿真表征结果 + 图 (SIMULATION_RESULTS.md, figs/)
├── docs/                   工程经验与审计记录
├── code_test.m             核心回归入口
└── *.md                    项目文档 (见 §8)
```

依赖方向单向：`reliability/` → `simulate/` → `solve/`。

---

## 7. 当前结论与适用范围

### 7.1 技术结论

1. **交付链路数学正确**：单帧拟合 → `per_zpoint` → `per_feature_round` → U(θ) → 护带判定
   经逐行审计确认无误（变量投影与 QR 解算、Schur 补协方差含背景重定心项、AR(1) 有效样本修正、
   WLS 外散布缩放、RSS 预算、ISO 14253-1 护带）。`code_test` 19 项在 MATLAB R2020a+ 全绿。
2. **算法无系统性伪斜率**：PSF 偶对称 + 对称 z 扫描 ⟹ 偶质心偏置在斜率中精确抵消；
   探针实测对称权重斜率因子 ≈ 1.1、奇分量处于噪声底。
3. **legacy 边缘法（A1/A2）是已验证的主测量路径**：gain ≈ 1、线性无偏直至规格点
   （0.20 → 0.205），U = 0.025 / 0.034 mrad 达标。
4. **交付物报告的 U(θ) 诚实保守**：4500-fit MC 下 κ_θ_real 全部 < 1（0.25–0.73）。
5. **本装置下 θ 的 σ_model ≈ 0**（挂钩 runout = 0 的显式假定），预算由 Type-A 统计项主导。

### 7.2 适用范围

本工具集适用于：在 **A1/A2 大尺度同心圆图案**上、**噪声 ≲ 30 DN**、台架满足**远心洁净假定**
（横向跳动可忽略或已独立标定扣除）的条件下，对双远心镜筒做 0.20 mrad 规格的远心度合格判定。
此场景下 A2 路径以接近 1 的增益、0.025 mrad 的扩展不确定度、经 MC 背书的诚实 U 支撑护带判定。

仿真层另适用于在引入实测前，系统标定算法在各"图案 × 离焦 × 噪声"组合下的能力边界。

### 7.3 限制条件

- **全部结果来自仿真**，仓库不含任何真实硬件测量数据。仿真证明的是"算法对不对"；
  "实测达不达标"取决于下面的仿真盲区。
- **奇对称系统源是仿真盲区，也是实测达标的首要制约**：台架横向跳动 runout（∝ z 的横移，
  唯一的一阶远心度驱动，σ_model = sens·runout 可与待测信号同量级）与彗差等奇像差
  （当前各向同性高斯 PSF 无法表达）。"σ_model ≈ 0"必须连同 runout = 0 的假定一并陈述。
- **模板法在规格量级位移下增益不足**：0.20 mrad 仅 0.12 px 位移，落在亚像素锁定区。
  A3 经 coarse→fine 初值播种后 gain ≈ 0.85（残 ~15% 尺度偏），A4/B5 因 legacy 不出心、
  无可用种子，增益仍不足。**模板法不可作为独立的合格判定依据**：系统性低估意味着
  临界件或超标件可能被读成接近零，属漏检风险。
- **图案与离焦的可用边界**：B1/B2/B4（线宽 ≤ 25 μm 双线）在 ±1.5 mm 下无有效拟合；
  B3 的 U = 0.167 mrad 超目标；A4 已在 acceptance 表中标为 Reject。小特征需把 z 半幅收到 ±0.5–1.0 mm。
- **噪声边界**：A2 legacy 在 ≥ 40 DN 时边缘检测失效；20–40 DN 之间的精确崩溃点尚未细化。
- **协方差假设**：σ̂²·G⁻¹ 假设残差为独立同分布白噪声；存在模型失配时残差有色，使 σ_fit 偏保守（安全方向）。
- **PSF 的 Airy 系数 0.42** 为峰值匹配的工程近似，非严格二阶矩。
- **放大率处理**：仿真器与模板在 M 的处理上存在一处差异，被 \|M\|=1 掩盖；\|M\|≠1 时需先修正。
- **σ_model 尚非 `compute_uncertainty_raw` 的独立相加项**：在 runout = 0 假定下其值 ≈ 0，
  当前预算不因此失真；框架完整性上待补。

### 7.4 后续工作

1. 补齐 A3 在窄离焦窗口（±0.5 mm）下的 legacy 可用性，细化 A2 的噪声达标边界（20–40 DN）。
2. 为 legacy 不出心的小/细图案（A4/B5）开发**不依赖 legacy 的亚像素初值**
   （强度质心粗定位 / LM 多起点 / 连续延拓），用 `probe_template_pixel_locking` 的增益曲线验收
   （0.20 mrad 处 gain ≈ 1、\|bias\| < 0.01）。
3. 在 MATLAB + parfor 大样本 MC 下把 z-offset / z-jitter 的真系统项压到 0.05 mrad 分辨以确认 ≈ 0。
4. 取得台架 runout / wobble 与像差规格后，将奇对称系统源显式量化为 σ_model 并入预算
   （runout 经现成传递函数；彗差需新增非对称 PSF 旋钮）。
5. 补多轮重复性 u_rep（N_round > 1）与跨视场经验 σ_model 校核。
6. 引入真实硬件数据，按"同一解算链路 + measurement 报告口径 + 仿真标定背书的 U"落地实测判定。

---

## 8. 技术文档索引

| 文档 | 内容 |
|---|---|
| [PROJECT_SPEC.md](./PROJECT_SPEC.md) | **计量规范**：被测量定义、测量链路、不确定度预算、可信度验证设计、实测接入流程 |
| [ARCHITECTURE.md](./ARCHITECTURE.md) | **代码架构**：三层分工、数据结构契约、流程图（Mermaid）、开发硬规则、测试体系 |
| [HOW_TO_USE.md](./HOW_TO_USE.md) | **操作手册**：跑端到端 / 改参数 / 读图 / 测精度，不读源码也能用 |
| [METHODOLOGY_PAPER.md](./METHODOLOGY_PAPER.md) | **方法学说明**（论文式，面向评审与对外说明）：背景 / 方法 / 结果 / 讨论 / 局限 |
| [SIGMA_MODEL.md](./SIGMA_MODEL.md) | **σ_model（Type-B 模型误差）**：奇/偶对称分层、stress 探针实测、传递函数与挂钩假定 |
| [results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md) | **仿真表征结果**：能力总表、θ-恢复、U 诚实性、噪声/帧数/z 范围、复现命令 |
| [solve/README.md](./solve/README.md) | **解算核心**：目录职责、独立打包与独立使用方式 |
| [tests/README.md](./tests/README.md) | **测试清单**：每个测试守护什么保证 |
| [docs/ENGINEERING_LESSONS.md](./docs/ENGINEERING_LESSONS.md) | **工程经验与审计记录**：可复用的方法学经验、代码审计结论、已知待办项 |

---

## 9. 开发硬规则（动手前必看）

完整列表见 [ARCHITECTURE.md §7](./ARCHITECTURE.md)，最容易踩的几条：

1. **禁 `inv()`** —— 全部左除 / QR / Cholesky；`test_no_inv_usage` 静态守护全仓。
2. 所有变量名带单位后缀（`_pix` / `_um` / `_mm` / `_mrad` / `_DN`）。
3. 阈值全部走 `cfg`，函数体内禁魔法数。
4. `cfg.estimator_mode = 'legacy'` 的默认行为必须 **bit-exact 不变**（`test_run_pattern_template_shadow` 守护）。
5. 新增字段走 **alias-only**，不重命名 / 删除旧字段。
6. struct array 字段集一致：任何拟合分支（成功 / 失败 / 兜底）返回同一字段集。
7. 测试用 `assert`，不允许"目视检查"。
