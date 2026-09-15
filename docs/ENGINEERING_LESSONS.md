# 工程经验与审计记录

> **本文用途**：记录对本项目仍有复用价值的**方法学经验、代码审计结论、已知限制与待办项**。
> 面向后续开发与评审，不参与日常使用；当前用法与结论见 [../README.md](../README.md)。

---

## 1. 代码审计结论

对仓库全部计算与分析源码做过逐文件逐行核查，结论：**交付物链路
「单帧 fit → per_zpoint → per_feature_round → U(θ) → verdict」数学正确、计量稳健。**

| 模块 | 核查点 | 结论 |
|---|---|---|
| `solve_linear_nuisance_qr` | `α = R\(Q'b)` 解 LS，A = QR economy，禁 `inv` | ✓ |
| `template_objective_center_only` | 模型 `I = b0 + bu·Δu + bv·Δv − a·T`，varpro，残差 `A·α − I` | ✓ |
| `template_jacobian_center_analytic` / `_fd` | 平移不变性 `∂T/∂u_c = −∂T/∂u_pix`，中心差分 + 复制边界 | ✓ 推导正确 |
| `template_center_covariance` | `J_θ = [−bu − a·∂T/∂u_c, …]`（**含常被漏掉的背景重定心项 −bu**）；Schur 补 `Σ_θ = σ̂²(J_θ⊥'J_θ⊥)⁻¹`，`σ̂² = ‖r‖²/(n−6)`，全 backslash | ✓ 标准 profile-likelihood 协方差 |
| `fit_template_center` 内置 LM | Marquardt 阻尼 `H = JtJ + λ·diag(JtJ)`、backslash 解、λ/3 收 ÷ λ×5 放 | ✓ 禁 inv |
| `render_ideal_pattern_mask` vs `render_concentric_circles` / `render_crosshair` | 暗区几何一致 | ✓ |
| `simulate_feature_patch` truth 注入 | `u_c_canvas = (u_true − 0.5)·S + 0.5` ↔ 输出像素 u_true 中心 | ✓ 精确 |
| `apply_PSF`（仿真）vs `build_psf_kernel_gaussian` + `apply_psf_to_template`（模板） | 有效像素 PSF σ 一致；仿真多一次 box-downsample | ✓ 有意失配（反演罪防护） |
| `compute_sigma_used` | `max(κσ_fit, σ_mc_floor, σ_model, σ_floor)` 保守合成；NaN/Inf 传递 | ✓ |
| `per_zpoint` | 四类 σ（repeat 帧散布/√N_eff、fit 协方差/√N_eff、max）+ AR(1) N_eff | ✓ |
| `per_feature_round.wls_qr_fit` | QR 禁 inv + `cov = R\(R'\I)·max(1, chi2_red)` 外缩放 | ✓ |
| `compute_uncertainty_raw` | `u² = sens²u_k² + u_stage² + u_rep²` RSS + 矢量合成 + k=2 | ✓ |
| `global_synth` + `combine_object_image_verdict` | worst-feature θ 及其 U；`θ̂ + U_k2 ≤ θ_spec`（ISO 14253-1 护带） | ✓ |
| `cfg_default` 物理常量 | M = −1、p = 2.5、NA = 0.068、λ = 0.625；A1:A2:A3:A4 半径严格 2:1:0.5:0.25 且单调；z 对称含 0；PSF 系数 0.5 = 均匀盘单轴 σ = R/2；spec 0.20 mrad、U_k2 目标 0.05 mrad | ✓ 逐一核对 |
| `build_mc_jobs` | phase 跨 z 恒定 → 零斜率验收的前提成立；`run_single_mc_fit` 的 truth = N/2 + phase 与 z 无关 → 零 θ 注入 | ✓ |
| `test_no_inv_usage` | 剥注释 / 字符串后 regexp 扫描 | ✓ |

**标准局限（非缺陷）**：

1. 协方差 `σ̂²·G⁻¹` 假设残差 i.i.d. 白噪声；存在模型失配时残差有色 → σ_fit 偏**保守**（安全方向）。
2. 亚像素锁定：干净亚像素点（phase = 0.5）精度 0.0001–0.002 pix；偏离点（phase = 0.25/0.75）
   单帧 bias 可达约 0.015 pix。因 PSF 偶对称，该 bias 偶于 z ⟹ 对 θ 斜率贡献 ≈ 0，不损 θ 无偏性。

---

## 2. 可复用的方法学经验

以下每条都由本项目的实测证据支撑，适用于任何"亚像素量级 + 需要诚实不确定度"的计量项目。

### 2.1 验证的量必须就是交付物会报告的量

不确定度验证的第一性问题是：**我验的这个量，交付物真的会报告它吗？**
若在一个旁路量（例如单帧内部的 σ 中间变量）上做校准，那么无论统计做得多精细，都不能回答
"交付物报出的 U(θ) 诚不诚实"。

**落地做法**：nominal 验证驱动直接把 MC records 送进**真实** `per_zpoint` → `per_feature_round`，
用交付物自报的 `U_kx` 作分母算 `κ_θ_real`，不重实现任何斜率 / SE 统计量
（`reliability/mc/validate_nominal_deliverable.m`）。

### 2.2 警惕同义反复的验收指标

若把 σ 按残差自身重新标定（`κ = max(1, √mean(r²))`），那么标定后的 `chi2_red ≡ 1` 是构造出来的，
"chi2 ≈ 1 ⟹ 标定有效"是循环论证，验证不了任何东西。

**判据**：一个合格的验收统计量，其**分子与分母必须来源独立**。
`κ_θ_real = std_m(θ̂_m) / mean_m(U_m)` 满足这一点 —— 分子是跨测量实测散布、分母是交付物自报
不确定度，二者不被构造成相等，因而真正检验了帧平均高斯性、跨 z 独立性与跨单元系统性。

> 注意区分：交付链路内 `wls_qr_fit` 的 `chi2_red` 是**跨 z 的拟合优度**，独立于权重构造，
> 是有信息量的量，正是它驱动了 √chi2_red 外散布缩放。

### 2.3 权重的对称性必须与噪声的对称性一致

用每 z 的帧 std 作权重（含约 47% 噪声）去拟合斜率时，**不对称的噪声权重会把偶对称的质心偏置
投影成假斜率**。实测：改用对称（OLS）权重后，跨相位的 θ 散布塌缩 3–12 倍
（A3 0.052 → 0.0076，A4 0.090 → 0.0072 mrad），回到噪声底，斜率因子 `kth_OLS ≈ 1.1`、
奇分量 `odd/flr ≈ 0.9`。

**经验**：噪声偶对称 ⟹ 权重也该偶对称。任何用随机权重处理"结构上偶对称"的系统量的做法，
都可能凭空制造出奇分量。

### 2.4 跨单元池化散布 ≠ 同单元内每帧随机噪声

把"跨相位池化散布"当作"同相位每帧随机噪声"去做 `rms_Nframe² = sys² + σ²/N` 的解析折算，
会得到帧平均反而**增大**散布的物理不可能结果（实测 A4：折算后 0.0395 > 单帧 0.0332）。
前者远大于后者，且含系统项。

**经验**：随机分量（可随帧 / 轮平均缩小）与系统分量（不随平均缩小）必须在 Type A / Type B
层面分开处理；需要多帧效应时**直接用多帧 MC 测量**，不要解析折算。

### 2.5 θ = 0 处的完美不蕴含非零 θ 的正确

模板法在 θ = 0 处表现优异（散布极小、U 诚实、良率 100%），却在规格量级位移下增益不足。
**θ = 0 是一个特殊点**：估计量被强烈约束在零附近时"看起来很精密"，恰恰掩盖了增益缺陷。

**经验**：**无偏性检验（θ = 0）与增益 / 线性度检验（θ ≠ 0）是两个独立的验收项，必须都做。**
本项目为此把 `run_precision_scan('theta', ...)` 的 θ-恢复扫描固化为常规验收。

### 2.6 亚像素锁定：先判"极小在哪"，再判"走不走得到"

面对"估计量跟不上真值"的现象，先用**判别性实验**区分两种机理：

- H1（真极小被推离真值，如渲染纹波）：把初值放到真值 → 估计量仍会跑掉。
- H2（优化器从坏初值迈不到真极小）：把初值放到真值 → 增益 ≈ 1、留得住。

本项目实测：init = 真中心时手写 LM 与 lsqnonlin 都得 gain ≈ 1.00 ⟹ **H2**。
旁证：lsqnonlin 逐 z `exitflag = 4, iter = 1`（一步即判收敛）；抗锯齿 aa 4 → 8 → 16 对
center-init 增益毫无影响（排除渲染）。判明 H2 后，修法只需**给一个更好的亚像素初值**
（coarse→fine 播种），而不是重做渲染或换模型。

**推论**：抗锯齿 aa 的收益有限且非单调（A3 在 aa ≈ 8 最优、aa = 16 反弹；代价随 aa² 增长），
因为偶偏置的根源是"模板 aa 与仿真 oversample = 10 的离散失配"，不是"越细越好"。

### 2.7 迭代节流会伪造"随离焦增长的系统偏置"

对大 \|z\| 限制 LM 迭代次数（如 max_iter = 12）会造成欠收敛，在数据上表现为一个漂亮的
"随离焦增大的偏置"，极易被误判为模型失配。

**经验**：任何"随某参数单调增长的偏置"，先排查**收敛充分性**再谈物理。代价是大 \|z\| 拟合变慢，
应以**看门狗 + 合理的迭代上界**（够收敛即可，如 ≤ 20）而不是固定小上限来控制。

### 2.8 隔离的可复现实验 > 复杂套件的一次输出

复杂一键套件输出的单个异常数，其可信度低于一个隔离的、能在两种环境（MATLAB / Octave）、
两种 solver 下逐行复现的机理实验。本项目的亚像素锁定结论正是由
**用户独立复跑 + 隔离机理探针 + 原始扫描**三源一致 + 判别性实验（init = truth）确立的。

**经验**：结论的强度取决于**独立来源的数量**与**是否有判别性实验**，不取决于跑了多大的套件。
为此把机理探针（`reliability/probes/probe_template_pixel_locking.m`）做成不依赖
Optimization Toolbox、Octave 可跑的独立脚本，是一项值得的投入。

### 2.9 结构对称性是最强的"免检"论证

PSF 偶对称 + 对称 z 扫描 ⟹ 偶质心偏置对 θ 斜率贡献**精确为零**。这一条把一整类亚像素伪影
（pixel-locking、相位相关偏置）在结构上隔离在被测量之外，省去了逐项量化的工作，
并把 σ_model 的分析正确聚焦到奇对称源（台架 runout、彗差）上。

**经验**：设计测量方案时，优先寻找能让干扰项**在被测量的定义上抵消**的对称性
（这里是"对称 z 栅格 + 偶对称 PSF"），它比事后建模补偿可靠得多。

---

## 3. 已知待办与限制（代码层）

| 项 | 内容 | 影响 |
|---|---|---|
| 放大率处理不一致 | 模板 `render_ideal_pattern_mask` 用 `du_um = du_pix·p/\|M\|`（正确映回 object μm）；仿真器 `render_concentric_circles` / `render_crosshair` 用 `r_um = canvas_dist · sim_sub_pix_um`（image-plane 子像素）后直接比 object 半径。**\|M\| = 1 时两者一致**；\|M\| ≠ 1 时仿真器按错误尺度渲染且与模板失配。建议：仿真器渲染统一除 M（或显式注明 radii 已是 image-plane），并加 `\|M\| ≠ 1` 的单测守护 | 当前项目 M = −1，无影响；扩展到 \|M\| ≠ 1 前必须先修 |
| 大 \|z\| 模板拟合偏慢 | 充分收敛后大离焦的模板渲染成本高；曾观察到 4500-run 的单帧 max 异常（判定为机器层 stall，非算法：4500 全成功 / 0 error）。建议加 per-fit 看门狗 + LM 迭代上界，或大 \|z\| 用更省的渲染 | 运维项，不影响正确性 |
| σ_model 尚非独立预算项 | `compute_uncertainty_raw` 当前按 `u²_alg + u²_stage + u²_rep` 合成；σ_model 经模板 σ_used 路径进入或待显式补入。在 runout = 0 假定下其值 ≈ 0，预算不因此失真 | 框架完整性待补 |
| 零远心度 QC 的辅助阈值 | 主判据是统计一致性 `\|θ̂\| ≤ k·σ_θ`（`cfg.zero_slope_qc_k_sigma = 2`）；`cfg.zero_slope_qc_threshold_mrad = 0.010` 仅作绝对量级参考，不单独判定 | 已按统计判据设计 |
| `demos/demo_z_range_sweep.m` | 固化 z 范围扫描数据表的字段与输出路径，指标值为 NaN 占位；实际的 z 范围精度分析用 `run_precision_scan('z', ...)` | 骨架，不产出结论 |

---

## 4. 历史脚手架的处置记录

早期的 nominal 标定曾围绕单帧 `σ_used` 这一旁路量生长出一套 coverage / κ / LUT / classify 机器，
其统计基底是 §2.2 所述的同义反复量，并一度报出 κ_θ = 5–21 的"严重失配"。诊断查明这是
§2.3 的权重不对称造成的估计器假象（对称权重下散布塌缩 3–12 倍、回到噪声底）。

处置：整套机器退役，nominal 验收改由 `validate_nominal_deliverable`（真实链路，κ_θ_real ≤ 1）
承担，单测 `test_validate_nominal_deliverable` 守护该口径。
`lookup_template_uncertainty_lut` 保留，接交付物模板路径、用于存 σ_model。

保留本节的价值在于 §2.1–2.4 四条经验的出处：**它们不是理论推演，而是这套脚手架付出的代价换来的。**
