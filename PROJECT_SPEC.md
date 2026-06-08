# 项目说明 (PROJECT_SPEC) — LS 双远心镜筒远心度测试 仿真与反算工具集

> 面向：接手的算法/计量工程师。读完应理解：**测什么、为什么仿真、算法怎么算、不确定度
> 怎么来、nominal 验证应该怎么做（修正后）、未来实测怎么测**。
> 配套：[ERROR_LOG.md](./ERROR_LOG.md)（审计/弯路）、[ARCHITECTURE.md](./ARCHITECTURE.md)
> （架构/工作流/开发参考）、[SUMMARY_REPORT.md](./SUMMARY_REPORT.md)（图文汇总）。历史背景/路线图见 [docs/archive/](./docs/archive/)。
>
> 本文以**计量学（GUM/ISO 14253）+ 统计推断**的严谨口径重写框架，纠正 Task 5 的设计偏差。

---

## 1. 背景与目标

测一只 **LS 双远心镜筒**的**远心度** θ 是否 ≤ **0.20 mrad**（产品规格 `cfg.theta_spec_mrad`）。
远心度 = 主光线相对光轴的残余倾角；双远心镜筒理想 θ=0，工艺残差需被测量验证。

**硬件**：|M|=1（M=−1 倒像），NA_obj=NA_img=0.068，λ=625 nm；相机 GMAX0505，5120²，
pixel pitch p=2.5 μm，12-bit。靶标 LBTEK RTS3Ee-P（亮场+暗特征），9 个图案 1 mm 间距：
A1–A4 同心圆（7 环，半径比 2:1:0.5:0.25）、B1/B2/B4/B5 双线十字、B3 单线十字。

**测量原理**（远心度↔离焦斜率）：远心度误差使**质心随离焦 z 线性平移**，
`du/dz = θ/sens`。沿 z 扫描、测每个 z 的质心、拟合直线、由斜率反算 θ：
```
θ_x_mrad = sens · k_x   ,  k_x = du/dz [pix/mm]
sens = p_um_per_pix / M  (object 侧)  或  p_um_per_pix (image 侧)   ; |M|=1 故 |sens|=2.5
```
（量纲：1 μm/mm ≡ 1 mrad。）θ = √(θ_x²+θ_y²)。

**不确定度目标**：`U_raw_target_k2_mrad = 0.05`（k=2 扩展不确定度）→ 标准不确定度
`u_target = U/2 = 0.025 mrad`。判定遵循 ISO 14253-1 护带：`θ̂ + U ≤ θ_spec` 才判 PASS。

---

## 2. 测量链路与不确定度（这是全项目的"交付物"，务必先懂）

一次"测量" = 对一个图案，在一组离焦 z（默认 `[-1.5,-0.5,0,0.5,1.5]` mm）各拍 `N_frame`（默认 10）
帧、共 `N_round`（默认 1）轮。链路（见 `per_zpoint.m`/`per_feature_round.m`/`compute_uncertainty_raw.m`）：

```
单帧:   图像 → 质心 (u_c,v_c) + 单帧拟合协方差 σ_fit        [fit_feature_center / fit_template_center]
单 z:   N_frame 帧 → u_mean ± σ_mean_wls                     [per_zpoint]
          σ_repeat = std(帧)/√N_eff           (Type A, 经验帧散布)
          σ_fit    = RMS(per-frame σ)/√N_eff  (协方差派生)
          σ_mean_wls = max(σ_repeat, σ_fit)    (默认 'max'，保守)
          N_eff: lag-1 AR(1) 修正帧间相关
跨 z:   WLS 直线 u(z)=b+k·z → k̂ ± u(k̂)                       [per_feature_round.wls_qr_fit]
          u(k̂) = WLS_SE(σ_mean_wls) × √max(1, chi2_red)       (external scatter scaling)
          chi2_red = 单测量内跨 z 的线性拟合优度 (≠ 同义反复)
θ:      θ̂ = sens·k̂ ; u(θ) = |sens|·u(k̂)
预算:   u²(θ) = u²_alg + u²_stage + u²_rep + u²_model          [compute_uncertainty_raw, RSS]
          u_alg  = 上面的 u(θ)（拟合斜率项，含帧散布+WLS）
          u_stage= cfg.u_stage_residual_*  (stage 标定残差, Type B)
          u_rep  = 多轮重复性 (N_round>1)
          u_model= 模型失配 σ_model (Task 6 stress 量化, Type B)
          U(θ)_k2 = 2·√(u²(θ))
判定:   θ̂ + U(θ)_k2 ≤ θ_spec ? PASS : FAIL                     [combine_object_image_verdict]
```

**关键计量点**：
- u(θ) 是 **per-measurement** 量（一次扫描的标准不确定度），由**单测量内**的帧散布/协方差传播而来。
- 跨单元（不同亚像素位置/视场点/镜头）的**系统性**差异是 **Type B（σ_model）**，**不在** per-measurement u(θ) 里，须单列进预算。
- `θ_spec=0.20`，`U_target_k2=0.05`：要测得准（U≤0.05）才能可靠判 0.20 的规格。

---

## 3. 为什么要仿真（仿真的目的）

实测时**没有真值**，无法直接知道算法对不对、U(θ) 报得诚不诚实。仿真的唯一目的：
**在已知 truth 的受控条件下，验证"算法+不确定度链路"本身是否可信**，从而：
1. 确认算法**无偏**（truth=0 时不伪造 θ；truth=θ₀ 时能恢复 θ₀）。
2. 确认报告的 **U(θ) 诚实**（实测散布与报告不确定度一致，即 coverage 正确）。
3. 量化在理想模型下达不到的部分（**σ_model**，模型失配），回填预算。
4. 标定「哪些 (pattern, z) 在大离焦下不可用」（acceptance 表）。

**仿真 PASS/FAIL 是"算法 QC"，不是"测量最终 verdict"**（语义分离，见 ARCHITECTURE「两个语义分离」）。

仿真器（`simulate_feature_patch`：oversample=10 + imgaussfilt + 降采样 + 噪声 + 12-bit）
与模板拟合前向模型（`render_template_patch`：aa=4 + conv2）**故意不同路径**（inverse-crime 防护）。

---

## 4. 算法细节

### 4.1 legacy（edge-based，A1–A4 / B 类）
- A 类 `fit_concentric_center`：7 环径向梯度边缘 + lsqnonlin 拟合同心圆中心；E5/E6 近邻
  paired-edge 处理。**大离焦失败**：z=±1.5 σ_PSF≈20 pix ≫ 最小环间距 → 边缘糊掉。
- B 类 `fit_crosshair_center`：投影 + 边缘对。细线在大 PSF 下同样糊。

### 4.2 PSF-aware template forward-model fit（Task 3–4，A3/A4/B 的救赎）
- 思路：大 PSF 抹掉高频边缘，但**整体灰度分布仍含中心信息** → 不做边缘检测，做**前向模型拟合**。
- 模型：`I = b0 + bu·Δu + bv·Δv − a·T(u_c,v_c)`，`T` = `render_template_patch`（mask⊗PSF，PSF 固定查 `compute_psf_sigma`）。
  - 非线性参数仅中心 `(u_c,v_c)`；线性 nuisance `[b0,bu,bv,a]` 用 **variable projection**（内层 QR，禁 inv）投影掉。
  - 初值 NCC（`ncc_initial_center`），外层 LM/lsqnonlin。
- 协方差 `template_center_covariance`：Fisher 信息 Schur complement 扣 nuisance → 2×2 中心协方差 → `σ_fit`。
- `σ_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)`（保守合成）。**注：κ/σ_mc_floor/σ_model 的来源与正确性见 ERROR_LOG E1/E2/E5。**

### 4.3 PSF 模型（`compute_psf_sigma`）
几何离焦圆盘（σ_geo=NA·|z|·1000·0.5 μm）⊕ Airy（σ_Airy=0.42·0.61λ/NA）正交合成。
**偶对称于 z**（用 |z|）。量级：z=0 ~0.94 pix，z=0.5 ~6.9，z=1.5 ~20.4 pix。
> 计量含义（ERROR_LOG E6）：偶对称 PSF + 对称 z 扫描 ⟹ 质心 bias 偶于 z ⟹ **系统性 θ 斜率 ≈ 0**。
> 故 truth=0 的 θ_fake 理论上应**噪声主导**（可平均压低），而非系统性伪斜率。

---

## 5. nominal 验证的正确设计（修正框架，取代 Task 5 弯路）

> **第一性原理**：nominal 该验证的，是**交付物会报告的 θ̂ 与 U(θ)**（§2 链路的输出），
> 不是某个旁路 σ。所以——**跑真实链路，别重实现**。

### 5.1 仿真矩阵（一个"测量"= 一条独立样本）
对每个待验 pattern，独立抽 `M` 个"测量"。每个测量 m：
- 抽一组**亚像素位置 phase**（u/v 独立连续，代表生产分布）；可选抽视场点/几何位姿（Task 6 扩展）。
- truth 注入：nominal 用 **θ_truth=0**（图案居中、无 z 相关平移）；另需 **θ_truth=θ₀≠0** 的恢复性测试。
- 每 z 拍 `N_frame` 帧（独立噪声）、`N_round` 轮。
- **跑真实链路** `per_zpoint`→`per_feature_round`→`compute_uncertainty_raw` → 得 `(θ̂_m, u(θ)_m, U_k2_m)`。

### 5.2 三个非冗余判据（统计严谨）
设 M 个测量得 `{θ̂_m}`、`{u(θ)_m}`（per-axis，x/y 各做）：

**(V1) 无偏性（Type-B 系统）**
`bias_θ = mean_m(θ̂_m)`（truth=0 时应=0）。门：`|bias_θ| ≤ f_bias·u_target`。
统计：`bias_θ` 的标准误 = `std(θ̂)/√M`；报 `|bias_θ|/SE`（是否统计可分辨）。
（4500-run 实测 ~0.002 mrad，<0.005，**无偏成立**。）

**(V2) U(θ) 诚实性（θ 层 coverage / κ_θ）—— 核心、非同义反复**
`κ_θ = std_m(θ̂_m) / rms_m(u(θ)_m)`，用**交付物自己报告的 `u(θ)_m`**（权重天然一致，含 max(repeat,fit)+chi2 缩放）。
- `κ_θ ≈ 1` → 报告 U(θ) 诚实（实测散布与之吻合）。
- `κ_θ > 1` → U(θ) 低估真实 θ 散布 = 存在**未被 per-measurement 不确定度捕获的跨单元系统性** = **σ_model**（Type B）。κ_θ 的值**量化** σ_model：`σ_model,θ = √(std² − rms_u²)`。
- 等价检查：`coverage_1σ = #{|θ̂_m| < u(θ)_m}/M ≈ 0.68`。
> **与同义反复 chi2 的区别**：κ_θ 比的是「跨测量实测散布」÷「per-measurement 报告 U」，二者**独立来源**，不被构造成 1。它检验帧平均高斯性、跨 z 独立性、**跨单元系统性**——这些 per-frame κ 都不保证。

**(V3) 适用性（绝对预算）**
`U_k2_m`（含 stage/rep/model 全项）的典型/分位（如 95%）`≤ U_target=0.05`。
- nominal 阶段 stage/rep=0、σ_model 由 (V2) 的 κ_θ 现场量化补入 → 得"诚实全 U"。
- 这是**预算判定**，nominal 给必要条件（`u_alg ≤ u_target`，从 `U_target/2` 严格导出），充分判定（全项）在 Task 7。
> **不在 nominal 设孤立 RMS 阈值**（ERROR_LOG E4）。

### 5.3 为什么这样就对了
- **无重实现**：θ̂/u(θ) 来自真实代码，杜绝 E5 的权重不一致。
- **非同义反复**：κ_θ/coverage 是真验证（E2 的病根被绕开）。
- **Type A/B 分清**：随机（帧/轮平均可缩）进 u(θ)；跨单元系统性进 σ_model（V2 量化、Task 6 stress 加严）。
- **绝对阈值有出处**：u_target=U_target/2，护带判定 θ̂+U≤spec，皆 GUM/ISO 标准，无需拍数。

### 5.4 σ_model 与 Task 6 的关系
(V2) 的 κ_θ 已能从 nominal 量化"跨亚像素相位"的系统性（phase-locking 那一类）。
Task 6 stress 在此之上加**显式扰动**（PSF 失配/几何公差/背景/环境）量化**其余** σ_model 分量。
σ_model 是 **Type-B 预算项**，**不**靠 κ 塞进 per-frame 随机 σ（ERROR_LOG E1）。

---

## 6. 未来拿到实测数据如何测试

实测**无 truth**，故策略是"把仿真校准好的诚实度搬到实测"：

1. **同一套链路**：实测每个 pattern 走相同 `per_zpoint`→`per_feature_round`→`compute_uncertainty_raw`，
   报告 `θ̂ ± U(θ)_k2`。`report_mode='measurement'`：首页只显 Measurement Verdict，**不显 truth/error**。
2. **U(θ) 的可信度来自仿真标定**：若仿真 (V2) 验得 `κ_θ≈1`，实测 U(θ) 可直接信；若 `κ_θ>1`，
   按标定的 `σ_model,θ`（per pattern×z，写入 `template_uncertainty_lut.mat`）在预算里补 Type-B 项。
3. **零远心度核验（可做的那部分）**：实测无法对未知单元验 θ=0，但可对**参考/标定靶**（已知近零远心度，
   或专门的零远心度校准位）走全链路，验 `θ̂≈0`，作为现场 algorithm-QC（`run_zero_telecentric_bias_sweep`，Task 7）。
4. **pattern×z acceptance gate**（Task 6/7）：大离焦/小 pattern 标为 Reject 的 (pattern,z) **不进 WLS**；
   LowWeight 降权。避免"伪精确"。
5. **判定**：`θ̂ + U(θ)_k2 ≤ θ_spec(0.20)` → PASS（ISO 14253-1 护带）；落在护带内 → 不确定（需复测/降 U）。
6. **多 round/多位置重复性**：实测 `N_round>1` 提供 `u_rep`；跨视场多点提供经验 σ_model 校核。

---

## 7. 当前进度与（修正后的）下一步

**已落地且正确**：Task 0–4 单帧链路；Step A 连续 phase + z 内层 ray + 多帧 MC 结构；
无偏性已实测成立（bias_θ≈0.002）；算法在干净点精度 0.0001–0.002 pix（核心定位健康）。

**已知错/待修**（见 ERROR_LOG）：E1（MC 验错了量）、E5（κ_θ 实现不一致）、E10（机器过度生长）。

**修正后的下一步（建议，待确认）**：
> **✅ 以下计划已全部落地（见 ERROR_LOG §6/§8）。** 结论：算法无偏、交付物 U(θ) 诚实（`κ_θ_real=0.25–0.68<1`）、偶对称预期坐实（κ_θ 假象来自旁路量权重）、旁路量机器已退役。

1. ~~写~~ **已写**一个接真实链路的 nominal 驱动：`reliability/mc/validate_nominal_deliverable.m` —— MC 每"测量"→ `per_zpoint`+`per_feature_round` → `(θ̂, U_kx)`，复用已存 records（不重拟合）。
2. ~~用它重测~~ **已测**各 pattern 的 **κ_θ_real（基于交付物 U_kx）+ bias**：无偏 ✓；`κ_θ_real<1` → U(θ) 诚实保守；偶对称坐实（pixel-locking 偶 bias 进残差被 √chi2 缩放覆盖，E13）。
3. ~~固化判据~~ **已固化** `κ_θ_real≤1` 进 `validate_nominal_deliverable` + 单测；**已退役删除** E2/E5/E10 的旧门与重实现（`compute_theta_slope_acceptance`/`compute_mc_coverage`/...）。
4. **下一步** Task 6 stress 量化 σ_model（per pattern×z；A4 判 Reject）；Task 7 接 WLS + 护带判定 + 报告。
