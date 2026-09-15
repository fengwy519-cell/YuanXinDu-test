# 计量规范 (PROJECT_SPEC) — LS 双远心镜筒远心度测试

> **读者**：接手的算法 / 计量工程师。读完应掌握：**测什么、链路怎么走、不确定度怎么来、
> 可信度怎么验、实测怎么接**。
> 本文以计量学（GUM / ISO 14253-1）+ 统计推断的口径定义交付物；
> 代码组织见 [ARCHITECTURE.md](./ARCHITECTURE.md)，操作见 [HOW_TO_USE.md](./HOW_TO_USE.md)，
> 结果见 [results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md)。

---

## 1. 被测量与规格

**被测量**：LS 双远心镜筒的**远心度 θ** —— 主光线相对光轴的残余倾角。理想双远心镜筒 θ = 0，
工艺残差需被测量并验证。

| 项 | 值 | cfg 字段 |
|---|---|---|
| 规格 | θ ≤ **0.20 mrad** | `theta_spec_mrad` |
| 不确定度目标 | U(θ) ≤ **0.05 mrad**（k=2）→ u_target = 0.025 mrad | `U_raw_target_k2_mrad` |
| 放大率 | M = −1（倒像，\|M\|=1） | `M_dimless` |
| 像素间距 | p = 2.5 μm/pix | `p_um_per_pix` |
| 数值孔径 | NA_obj = NA_img = 0.068 | `NA_obj_dimless` / `NA_img_dimless` |
| 主波长 | λ = 0.625 μm | `lambda_um` |
| 探测器 | GMAX0505，5120×5120，12-bit（0–4095 DN） | `sensor_*` |
| 离焦扫描 | z = [−1.5, −1.0, −0.5, 0, 0.5, 1.0, 1.5] mm | `z_nominal_mm` |
| 采样 | 每 z 10 帧 × 1 轮 | `N_frame` / `N_round` |

**靶标**：LBTEK RTS3Ee-P 反色标定板（亮场背景 + 暗特征），9 个图案按 1 mm 中心间距排成九宫格
（行 = v，列 = u）：

```
A1  B1  A2
B2  B3  B4
A3  B5  A4
```

- **A1–A4**：七环同心圆，四暗三亮环带，半径比严格 2:1:0.5:0.25（A1 最大、A4 最小）。
  A2 的相邻边缘间距跨越近两个数量级：最小约 1.56 pix（最内侧 E5/E6 对），最大约 51.6 pix。
- **B1/B2/B4/B5**：双线十字（线宽 6.25 / 12.5 / 25 / 100 μm，双线间空隙 = 2 × 线宽）；
  **B3**：单线十字（线宽 50 μm）。全部长度 500 μm。

**坐标约定**：MATLAB 1-based。u = 列号（X，向右为正），v = 行号（Y，向下为正），
左上角像素中心为 (1,1)。

---

## 2. 测量原理与灵敏度

远心度误差使成像质心随离焦 z **线性平移**：

```
du/dz = θ / sens

θ_x_mrad = sens · k_x     k_x = du/dz  [pix/mm]
sens = p_um_per_pix / M   (object 侧)      sens = p_um_per_pix   (image 侧)
|M| = 1  →  |sens| = 2.5                   （量纲恒等式：1 μm/mm ≡ 1 mrad）
θ = √(θ_x² + θ_y²)
```

**难度量级**：θ = 0.20 mrad 在 ±1.5 mm 全程扫描中只产生约 **0.12 pix** 的质心位移幅值。
待测信号是亚像素乃至亚十分之一像素量级 —— 这决定了对算法偏置与不确定度诚实性的审查标准。

**偶对称结构事实**：PSF 模型取 \|z\|，对 z 严格偶对称。最小二乘斜率正比于 `Σ z·b(z) / Σ z²`，
偶函数 b(z) 与奇因子 z 在对称区间求和为零 ⟹ **任何偶对称于 z 的质心偏置对 θ 斜率贡献精确为零**。
θ 只对**奇对称于 z** 的质心运动敏感。该性质是本项目区分"真远心度"与"亚像素伪影"的结构依据，
也决定了 σ_model 的分层方式（§6）。

---

## 3. 测量链路与不确定度预算（交付物定义）

一次"测量" = 对一个图案，在一组离焦 z 各拍 `N_frame` 帧、共 `N_round` 轮。

### 3.1 单 z 聚合 — `per_zpoint`

对每个 z 的 N 帧做 QC 剔除 → NaN 删除 → 基于 MAD 的稳健 3σ 剔除，取质心均值，并给出四类 σ：

| 量 | 定义 | 类型 |
|---|---|---|
| `σ_repeat` | `std(帧) / √N_eff` | Type A（经验帧散布） |
| `σ_fit` | `RMS(per-frame 协方差 σ) / √N_eff` | 协方差派生 |
| `σ_gate` | `max(σ_repeat, σ_fit)` | 算法门限用 |
| `σ_wls` | 按 `cfg.sigma_mean_combine_str`（默认 `'max'`，保守）供下游 WLS 使用 | — |

**有效样本数** `N_eff = N·(1−|ρ₁|)/(1+|ρ₁|)`（lag-1 AR(1) 修正），防止温漂 / 机械漂移导致的
帧间相关使 `std/√N` 低估均值不确定度。`|ρ₁| < cfg.autocorr_rho_gate` 时取 `N_eff = N`。

### 3.2 跨 z 斜率 — `per_feature_round`

对各 z 的均值质心做 WLS 直线拟合，严格按固定顺序执行：

```
NaN 删除 → σ 下限 (cfg.sigma_floor_pix) → 权重 → QR 分解 → rcond 病态检查
        → 解算 β = [b, k] → external scatter scaling
```

全程以左除 / QR 替代矩阵求逆。斜率不确定度采用**外散布缩放**：

```
u(k̂) = WLS_SE(σ_wls) × √max(1, chi2_red)
```

`chi2_red` 是**单次测量内、跨 z 的线性拟合约化卡方**（拟合优度）。拟合优度变差时放大不确定度、
偏好时不缩小（取 max(1,·) 保守）。这是整条链路诚实性的关键机制：未建模偏置进入残差时，
报告的不确定度被自动放大以吸收它。

> 注意与"同义反复的 chi2"区分：链路内的 `chi2_red` 来自**独立于权重构造的跨 z 残差**，是有信息量的
> 拟合优度；任何把 σ 按残差自身重标定后再回头检查 chi2 ≈ 1 的做法都是循环论证，不能作为验收判据。

### 3.3 预算合成 — `compute_uncertainty_raw`

```
θ̂ = sens · k̂                u(θ) = |sens| · u(k̂)
u²(θ) = u²_alg + u²_stage + u²_rep        (RSS)
    u_alg   = 上式 u(θ)（斜率拟合项，含帧散布 + WLS 外缩放）
    u_stage = cfg.u_stage_residual_{x,y}_mrad   (stage 标定残差, Type B)
    u_rep   = 多轮重复性 (N_round > 1 时由轮间散布给出)
U(θ)_k2 = 2 · √u²(θ)
```

θ 接近零时（`|θ| < cfg.theta_zero_floor_mrad`）矢量合成退化为分量相加的保守形式。

**σ_model（模型失配，Type B）的位置**：按设计经单帧 `σ_used` 进入模板法的 σ_fit 路径，
或作为独立预算项显式补入。在当前装置假定下其值 ≈ 0（§6），故当前预算不因此失真。

### 3.4 判定 — `global_synth` + `combine_object_image_verdict`

跨轮聚合取各特征远心度的中位数与最差特征，按 **ISO 14253-1 护带**：

```
θ̂_max + U(θ)_k2 ≤ θ_spec  ?  PASS : FAIL
```

落在护带内 → 不确定，需复测或降低 U。

### 3.5 计量要点

- u(θ) 是 **per-measurement** 量（一次扫描的标准不确定度），由**单测量内**的帧散布 / 协方差传播而来。
- 跨单元（不同亚像素相位、视场点、镜头）的**系统性**差异是 **Type B（σ_model）**，
  **不在** per-measurement u(θ) 里，须单列进预算。
- 阈值有出处：`u_target = U_target/2` 由 k=2 定义导出；护带判定由 ISO 14253-1 导出。两者都无需人为拍数。

---

## 4. 仿真的作用

实测**没有真值**，无法直接判断算法对不对、U(θ) 报得诚不诚实。仿真的唯一目的是
**在已知 truth 的受控条件下验证"算法 + 不确定度链路"本身可信**：

1. 确认算法**无偏**（truth = 0 时不伪造 θ；truth = θ₀ 时能线性恢复 θ₀）；
2. 确认报告的 **U(θ) 诚实**（实测散布与报告不确定度一致，即 coverage 正确）；
3. 量化理想模型下达不到的部分（**σ_model**），回填预算；
4. 标定「哪些 (pattern, z) 不可用」（acceptance 表）。

**语义分离**：仿真 PASS/FAIL 是"算法 QC"，不是"测量最终 verdict"。由 `cfg.report_mode`
（`'simulation'` 含 truth/error/coverage；`'measurement'` 首页只显 Measurement Verdict）切换。

**反演罪防护**：仿真器 `simulate_feature_patch`（oversample = 10 + 高斯模糊 + 10×10 降采样 +
噪声 + 12-bit 量化）与模板拟合前向模型 `render_template_patch`（aa = 4 + `conv2`）
**故意走不同离散化路径**。仿真器另备 stress 旋钮（`build_stress_params`：背景曲率、
台架 runout、靶标尺度公差、额外 PSF 模糊），可只向仿真器注入扰动而对拟合保密（§6）。

---

## 5. 算法细节

### 5.1 legacy 边缘法（默认，`cfg.estimator_mode = 'legacy'`）

- **A 类** `fit_concentric_center`：拟合背景平面 → 取正特征信号 → 沿 `fit_edge_num_angles`(720)
  条径向方向以梯度峰 + 抛物线亚像素细化提取 7 环边缘 → LM 非线性最小二乘同时拟合圆心与径向标度
  → 3σ 稳健剔除并重拟合 → QR 分解由雅可比给出 2×2 中心协方差。
  最内侧 E5/E6 边缘间距仅约 1.56 pix，由 `fit_paired_*` 配对边逻辑专门处理。
  检出环数不足时触发 Tier-2 兜底：固定标度的外环（R7）拟合。
- **B 类** `fit_crosshair_center`：投影 + 边缘对定位交点。
- **适用边界**：σ_PSF 远超最小环间距 / 线宽时（大离焦、小图案、细线）高频边缘被抹平，
  边缘检测失效。z = ±1.5 mm 处 σ_PSF ≈ 20 pix，远超 A4 的最小环间距 ≈ 1.6 pix。

### 5.2 PSF-aware 模板前向模型拟合（`fit_template_center`）

大 PSF 抹掉高频边缘，但整体灰度分布仍含中心信息 —— 因此不做边缘检测，做前向模型拟合：

```
I = b0 + bu·Δu + bv·Δv − a·T(u_c, v_c)
T = render_template_patch(mask ⊗ PSF)       PSF 由 compute_psf_sigma 固定给出
```

- **变量投影 (VarPro)**：非线性参数只有中心 `(u_c, v_c)`；线性 nuisance `[b0, bu, bv, a]`
  在内层由 `solve_linear_nuisance_qr` 以 QR 投影消去（遵守全项目禁 `inv()` 规则）。
- **初值（coarse→fine）**：`cfg.template_seed_from_legacy = true` 时，
  模板优化器的初值播种到同帧 legacy 拟合得到的**亚像素质心**，并跳过 NCC 粗定位
  （NCC 会把好的亚像素初值重定位回整数栅格）。legacy qc 失败或越界时回退到 patch 中心 + NCC。
  该路径仅在 `estimator_mode ≠ 'legacy'` 时生效，legacy 数值 bit-exact 不变。
- **外层优化器**：`cfg.template_solver = 'lm'`（手写 Levenberg–Marquardt，走左除，
  不依赖 Optimization Toolbox，Octave 可跑）；亦可选 `'lsqnonlin'` / `'auto'`。
  手写 LM 以"是否曾接受过步长"区分"已收敛于极小后停步"与"从初值就迈不动"。
- **协方差**：`template_center_covariance` 由 Fisher 信息的 Schur 补投影掉 nuisance 得 2×2 中心协方差
  （含常被遗漏的背景重定心项 −bu），附病态 / 低可观测度检测 → `σ_fit`。
- **保守合成**：`σ_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)`，
  LUT 未建立时（`cfg.template_uncertainty_mode = 'stub'`）取 cfg 默认常量。
- **适用边界**：小亚像素位移下增益不足（亚像素锁定）。见 §7 与
  [results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md)。

### 5.3 PSF 模型 `compute_psf_sigma`

```
σ_geo  = cfg.psf_geom_disk_to_sigma_factor · R_geo ,  R_geo = NA·|z|·1000 μm  (factor = 0.5)
σ_Airy = cfg.psf_airy_sigma_factor · 0.61λ/NA                                  (factor = 0.42)
σ_psf  = √(σ_geo² + σ_Airy²)                     [μm → pix]
```

量级：z = 0 约 0.94 pix（衍射主导）；z = ±0.5 约 6.9 pix；z = ±1.5 约 20.4 pix（几何离焦主导）。
取 \|z\| ⟹ 对 z 严格偶对称（§2）。Airy 系数 0.42 为峰值匹配的工程近似（1/e² 匹配可取 0.45），
非严格二阶矩。

---

## 6. 可信度验证设计

**第一性原理**：nominal 验证要验的，是**交付物真正会报告的 θ̂ 与 U(θ)**（§3 链路的输出）。
因此验证驱动**直接跑真实链路**（`reliability/mc/validate_nominal_deliverable.m` 把已存的 MC
per-frame records 送入真实 `per_zpoint` → `per_feature_round`），不重实现任何统计量。

### 6.1 仿真矩阵

对每个待验 pattern 独立抽 M 个"测量"。每个测量 m：

- 抽一组**亚像素位置 phase**（u/v 独立连续采样，代表生产分布）；可选抽视场点 / 几何位姿；
- truth 注入：nominal 用 **θ_truth = 0**；准确度另由 **θ_truth = θ₀ ≠ 0** 的恢复性扫描验证；
- 每 z 拍 `N_frame` 帧（独立噪声）、`N_round` 轮；
- 跑真实链路得 `(θ̂_m, u(θ)_m, U_k2_m)`。

### 6.2 三个非冗余判据

设 M 个测量得 `{θ̂_m}`、`{u(θ)_m}`（per-axis，x/y 各做）：

**(V1) 无偏性（Type-B 系统）**
`bias_θ = mean_m(θ̂_m)`（truth = 0 时应为 0）。标准误 = `std(θ̂)/√M`；报 `|bias_θ|/SE` 判断是否统计可分辨。

**(V2) U(θ) 诚实性 — 核心判据**
```
κ_θ_real = std_m(θ̂_m) / mean_m(交付物报告的 U_m)
```
- κ ≈ 1 → 报告 U(θ) 恰好覆盖真实跨测量散布；
- κ < 1 → 诚实保守，不低估；
- κ > 1 → 低估，存在未被 per-measurement 不确定度捕获的跨单元系统性 = σ_model，
  可由 `σ_model,θ = √(std² − rms_u²)` 量化。

等价检查：`coverage_1σ = #{|θ̂_m| < u(θ)_m}/M ≈ 0.68`。

**该判据非同义反复**：分子是跨测量实测散布、分母是交付物自报不确定度，**来源独立**，
不被构造成 1。它真正检验帧平均的高斯性、跨 z 独立性与跨单元系统性。

**(V3) 适用性（绝对预算）**
含 stage / rep / model 全项的 `U_k2` 典型值 / 分位（如 95%）≤ `U_target = 0.05`。
nominal 阶段的必要条件是 `u_alg ≤ u_target = U_target/2`。

### 6.3 σ_model 的分层与量化

σ_model 是 **Type-B 预算项**。由 §2 的偶对称论证，θ 只对奇对称于 z 的质心运动敏感，据此分三层：

| 层 | 扰动 | 机理 | θ 的 σ_model |
|---|---|---|---|
| 结构零 | 靶标对称线缝公差、z 标度误差 | 保持特征对称且 z 栅格对称 → 偶 → 抵消 | **精确 0** |
| 偶-破对称 | 纯轴向 z-offset、z-jitter | 真质心曲线对对称特征平坦，相位平均后系统项 ≈ 0 | ≈ 0 |
| 奇源 | **台架 runout**（横向 ∝ z）、彗差等奇像差 | 质心随 z 线性移 → 直接进斜率 | **sens · 幅值** |

量化方式：stress 扰动**只注入仿真器**、拟合不知情，则 `θ̂ − θ_true` 即该扰动的 σ_model
（`reliability/mc/run_sigma_model_probe.m`）。当前装置结论与挂钩假定见 [SIGMA_MODEL.md](./SIGMA_MODEL.md)。

### 6.4 QC 与验收门

| 层 | 门 |
|---|---|
| 单帧 | 边界触碰、饱和、残差 RMS、中心协方差上限（硬门）；不删点的算法警告门 |
| 单 z | 最少有效帧数 `N_frame_min`、truth 一致性检查 |
| 跨 z | 最少有效 z 点数 `N_z_min`、z 分布平衡警告、残差 RMS / max 门、`chi2_red` 警告 |
| pattern × z | `lookup_pattern_z_acceptance`：Reject（不进 WLS）/ LowWeight（σ_wls 放大降权）/ Pass |
| 零远心度 | `run_zero_telecentric_bias_sweep`：主判据 `|θ̂| ≤ k·σ_θ`（与零统计一致，k = `cfg.zero_slope_qc_k_sigma` = 2） |

acceptance 表由 cfg 直接驱动（`acceptance_reject_patterns` 默认 `{'A4'}`；
`acceptance_lowweight_patterns` + `acceptance_lowweight_abs_z_mm` + `lowweight_sigma_multiplier`），
由 `cfg.use_pattern_z_acceptance` 开关控制，默认 `false` 以保持数值逐位不变。

---

## 7. 已验证的结论与边界

| 结论 | 证据 |
|---|---|
| 交付链路数学正确 | 逐行代码审计（见 [docs/ENGINEERING_LESSONS.md](./docs/ENGINEERING_LESSONS.md)）+ `code_test` 19 项全绿 |
| 算法无系统性伪斜率 | 偶对称论证 + `probe_phase_systematic` 实测：对称权重斜率因子 ≈ 1.1、奇分量在噪声底 |
| legacy (A1/A2) 线性无偏至规格点 | θ-恢复扫描：0.20 → 0.205 / 0.208，全程 \|bias\| < 0.006 mrad |
| 交付物 U(θ) 诚实保守 | 4500-fit MC 真实链路 per-phase：κ_θ_real 全部 < 1（0.25–0.73） |
| 本装置 θ σ_model ≈ 0 | stress 探针分层 + runout = 0 的显式假定（[SIGMA_MODEL.md](./SIGMA_MODEL.md)） |

**边界条件（必须与结论一并陈述）**：

- κ_θ_real 只保证 **θ = 0 处** U 的诚实性；非零 θ 的准确度由 θ-恢复扫描单独保证。
- 模板法在规格量级位移（0.20 mrad → 0.12 pix）下增益不足：A3 经 coarse→fine 初值播种后
  gain ≈ 0.85，A4/B5 无 legacy 种子时增益仍不足。**模板法不可作为独立的合格判定依据**
  —— 系统性低估会把临界件 / 超标件读成接近零（漏检）。
- 全部结果来自仿真；奇对称系统源（台架 runout、彗差）是仿真盲区，也是实测达标的首要制约。

---

## 8. 实测接入流程

实测无 truth，策略是"把仿真校准好的诚实度搬到实测"：

1. **同一套链路**：实测每个 pattern 走相同的 `fit_feature_center` → `per_zpoint` →
   `per_feature_round` → `compute_uncertainty_raw`，报告 `θ̂ ± U(θ)_k2`。
   设 `cfg.report_mode = 'measurement'`：首页只显 Measurement Verdict，不显 truth / error。
2. **U(θ) 的可信度来自仿真标定**：仿真已验 `κ_θ_real < 1` ⟹ 实测 U(θ) 可直接信；
   若某配置下 κ > 1，按标定的 `σ_model,θ`（per pattern×z）在预算里补 Type-B 项。
3. **估计器选择**：用 legacy（A1/A2），在 §7 的边界内判定。
4. **噪声控制**：A2 legacy 要求噪声 ≲ 30 DN；实测用暗场 / 平场测真实 σ。
5. **acceptance gate**：把大离焦 / 小特征下不可用的 (pattern, z) 标为 Reject，避免"伪精确"。
6. **零远心度核验**：对参考 / 标定靶（已知近零远心度）走全链路验 `θ̂ ≈ 0`，作为现场 algorithm-QC。
7. **判定**：`θ̂ + U(θ)_k2 ≤ 0.20 mrad` → PASS（ISO 14253-1 护带）；落在护带内 → 复测或降 U。
8. **重复性与系统源**：`N_round > 1` 提供 `u_rep`；跨视场多点提供经验 σ_model 校核；
   **量台架 runout 并扣除**是把 U 压到 0.05 mrad 的关键一步（传递函数
   `θ_runout[mrad] ≈ runout[μm/mm 对焦行程]`）。

**仿真成果到实测的可迁移性**：

| 维度 | 可迁移性 |
|---|---|
| 算法正确性 / 无偏性 | ✅ 直接转移（纯逻辑，与噪声无关） |
| 估计器特性（legacy gain ≈ 1 / 模板小位移增益不足） | ✅ 转移（是估计器 × 亚像素结构的性质） |
| U 的随机部分 | ✅ **数据驱动**：`σ_repeat = std(逐帧质心)/√N`，实测自测真实 σ → U 自动跟真实噪声走 |
| 奇对称系统误差 | ⚠️ **仿真盲区**：台架 runout、非对称 PSF / 像差 —— 需实测标定后代入预算 |
