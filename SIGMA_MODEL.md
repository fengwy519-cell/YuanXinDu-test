# σ_model — 模型失配（Type-B）的结构性结论

> **问题**：仿真器的"真实成像"与拟合所用的近似模型之间存在失配；该失配对**交付物 θ**
> 的系统影响即 σ_model（Type-B 不确定度分量）。
> **做法**：扰动**只注入仿真器**，拟合 / 模板**不知情**（仍用名义几何、平面背景、各向同性高斯 PSF），
> 于是 `θ̂ − θ_true` 就是该扰动的 σ_model。
> 配套：[PROJECT_SPEC.md §6.3](./PROJECT_SPEC.md) · [results/SIMULATION_RESULTS.md §9](./results/SIMULATION_RESULTS.md)

---

## 1. 核心结构结论：θ 只对奇-in-z 的质心运动敏感

θ 由**对称 z 栅格上的质心斜率**定义。最小二乘斜率正比于 `Σ z·b(z) / Σ z²`，因此任何使质心随 z
做**偶函数**移动的扰动，在斜率上**精确抵消**（奇 × 偶 在对称栅格求和 = 0）。据此把扰动分三层：

| 层 | 扰动 | 机理 | θ 的 σ_model |
|---|---|---|---|
| **结构零** | 靶标对称线缝公差、z 标度误差 | 保持特征对称**且** z 栅格对称 → 亚像素偏置仍精确偶 → 抵消 | **精确 0**（探针实测 0.00000） |
| **偶-破对称** | z-offset（对焦零点失准）、z-jitter | 真质心曲线对对称特征是平的 → 相位平均后系统项 ≈ 0；栅格不对称会暴露亚像素偏置，但该部分已被 nominal U(θ)/κ_θ_real 预算覆盖 | 相位平均后 ≈ 0 |
| **奇源** | **台架 runout**（横向 ∝ z）、彗差等奇像差 | 质心随 z 线性移 → 直接进斜率 | **sens · 幅值**（唯一一阶驱动） |

---

## 2. 框架实现（默认 off → bit-exact）

| 组件 | 作用 |
|---|---|
| `simulate/core/build_stress_params.m` | stress 旋钮（默认全 0）：`bg_curvature_DN_per_pix2`、`runout_u/v_pix_per_mm`、`geom_radial_scale_err`、`psf_extra_sigma_pix` |
| `simulate_feature_patch` / `add_background_and_noise` | 各注入点带"≠ 默认"守卫；旋钮全 0 时仿真数值逐位不变 |
| `reliability/mc/run_single_mc_fit.m` | 透传 `job.stress`（→ `params.stress`）与 `job.z_err_mm`（仿真用 `z_actual = commanded + z_err`，拟合 / 分析仍用 commanded）；默认无 → bit-exact |
| `reliability/mc/run_sigma_model_probe.m` | baseline 与各 scenario 同相位重跑；每 ray 取无权斜率 `θ̂ = sens·slope(u vs z_commanded)`（image 模式，sens = 2.5 μm/pix）。σ_model = Δbias（系统）/ Δstd（散布） |

---

## 3. 探针实测（A3，8 相位，noise = 0，256 窗）

```
scenario            ax | bias_mrad   std_mrad    解读
baseline               |  0.00000    0.00000     结构零 ✓
z_scale_10um@1.5       |  0.00000    0.00000     结构零 (z 栅格仍对称) ✓
target_tol_0.5um       |  0.00000    0.00000     结构零 (对称几何, z 无关) ✓
z_offset_+10um      u  |  0.34166    0.91997     std ≫ bias → 亚像素偏置主导 (noise=0, 8 相位欠平均)
z_jitter_pm10um     u  | -0.05023    0.08379     同上, 量级更小
runout_0.01pix/mm   u  | -0.20779    0.36929     真值 +0.025 被亚像素偏置淹没 (信号 < 噪声)
--- 框架校验 (大 runout 越过亚像素偏置地板) ---
runout_1.0pix/mm    u  |  2.52538    0.00757     期望 sens·1.0 = 2.500 ✓ (1% 内, 干净)
runout_1.0pix/mm    v  | -0.07327    0.44353     期望 0 ✓
runout_0.5pix/mm    u  |  0.97751    0.23316     期望 1.25; 偏低 = 该幅值的亚像素位移未跨整像素
```

**校验结论**：框架对奇源以正确灵敏度检出（runout 1.0 → 2.525 ≈ 2.5）。结构零项精确为 0。
偶-破对称项（z-offset 等）在 noise = 0 / 8 相位下被亚像素偏置的散布淹没；要把其**真系统项**
压到 < 0.05 mrad 的分辨，需要 MATLAB + parfor 的大样本（noise + 多相位，物理上压制亚像素偏置）。

---

## 4. 当前装置下的结论

**装置规格**：靶标线缝公差 ±0.5 μm（对称）、Z 定位 ±10 μm、runout / 背景曲率 / M 误差 = 0。

**已确认的输入条件**：

- Z 定位 ±10 μm 为**纯轴向**（无横向漂移 / wobble）→ 偶源 → θ 的 σ_model ≈ 0。
- 台架 runout：**假定远心洁净（= 0）**，作为**显式记录的假定**（非实测值）。

逐项：

| 源 | 分层 | σ_model |
|---|---|---|
| 靶标公差 ±0.5 μm | 结构零（对称、z 无关） | 0 |
| Z ±10 μm 纯轴向 | 偶源；对对称靶标 + 各向同性 PSF，真系统项 ≈ 0；暴露的亚像素偏置已在 nominal U(θ)/κ_θ_real 内 | ≈ 0 |
| 台架 runout | 奇源 | 0（按假定） |

> ### ⇒ 结论：本测量装置下 **θ 的 σ_model ≈ 0**（可忽略）
>
> θ 的不确定度预算由 **Type-A 统计项**（噪声 + 跨相位亚像素散布，已在 nominal U(θ) 中经
> κ_θ_real 验证诚实）主导；**模型误差不是限制因素**，无需额外的 σ_model 底。

**挂钩假定**：上述成立的前提是台架**远心洁净（runout = 0）**。runout 是唯一的一阶 θ 驱动，
传递函数：

```
θ_runout [mrad] ≈ runout [μm/mm 对焦行程]
```

一旦实测或规格给出非零 runout，直接代入即得该预算行（框架已就绪：`job.stress.runout_*`）。
**引用"σ_model ≈ 0"时必须连同这一假定一并陈述。**

---

## 5. 待补

1. 用 nominal 规模 MC（noise = 20 + 多帧 + 30 相位）跑 stress，把 z-offset / z-jitter 的真系统项
   压到 < 0.05 mrad 量级以确认 ≈ 0（需 MATLAB + parfor）。
2. 取得 runout / wobble 规格或实测值 → σ_model = sens · runout，直接入预算。
3. 增加**非对称 PSF（coma）旋钮**以覆盖奇像差的 σ_model。
