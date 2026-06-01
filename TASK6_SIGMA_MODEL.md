# Task 6 — σ_model (Type-B 模型误差) 框架与发现

## 目标
量化"仿真器真实成像 vs 拟合所用近似模型"之间失配对**交付物 θ(远心度)** 的系统影响
= σ_model(Type-B)。做法: 扰动**只注入仿真器**, 拟合/模板**不知情**(仍用名义几何、
平面背景、各向同性 Gaussian PSF), 则 θ̂ − θ_true = 该扰动的 σ_model。

## 框架(已落地, default-off → bit-exact)
- `src/simulation/build_stress_params.m` — stress 旋钮(默认全 0):
  `bg_curvature_DN_per_pix2`, `runout_u/v_pix_per_mm`, `geom_radial_scale_err`,
  `psf_extra_sigma_pix`。
- `simulate_feature_patch` / `add_background_and_noise` — 各注入点 `~=默认` 守卫,
  off-path 与原仿真 bit-exact(`test_simulate_feature_patch_bit_exact` 通过)。
- `run_single_mc_fit` — 穿 `job.stress`(→params.stress) 与 `job.z_err_mm`
  (仿真用 z_actual=commanded+z_err, 拟合/分析仍用 commanded)。默认无 → bit-exact。
- `src/mc/run_sigma_model_probe.m` — baseline 与各 scenario 同相位重跑, 每 ray 取
  无权斜率 θ̂=sens·slope(u vs z_commanded)(sens=p_um_per_pix=2.5 μm/pix, image 模式;
  "1 μm/mm = 1 mrad")。σ_model = Δbias(系统) / Δstd(散布)。

## 核心结构发现: θ 只对**奇-in-z** 质心运动敏感
θ 由**对称 z 栅格上的质心斜率**定义 → 任何使质心随 z 做**偶函数**移动的扰动, 在斜率上
**精确抵消**(奇×偶 在对称栅格求和=0)。据此分三层:

| 层 | 扰动 | 机理 | θ σ_model |
|---|---|---|---|
| **结构零** | 靶标线缝公差(对称), z-scale 误差 | 保持特征对称 **且** z 栅格对称 → pixel-lock 仍精确偶 → 抵消 | **精确 0**(探针实测 0.00000) |
| **偶-破对称** | z-offset(对焦零点失准), z-jitter | 真质心曲线对对称特征是**平的** → 相位平均后系统项≈0; 但**打破栅格对称→暴露 pixel-lock**(已在 nominal U(θ)/κ_real 预算内, E13) | 相位平均后 ≈0(新增 σ_model≈0) |
| **奇源** | **台 runout**(横向∝z), coma 等奇像差 | 质心随 z 线性移 → 直接进斜率 | **sens·幅值**(唯一一阶驱动) |

## 探针实测(A3, 8 相位, noise=0, 256 窗)
```
scenario           ax | bias_mrad  std_mrad   解读
baseline              | 0.00000   0.00000    结构零 ✓
z_scale_10um@1.5      | 0.00000   0.00000    结构零(z 栅格仍对称) ✓
target_tol_0.5um      | 0.00000   0.00000    结构零(对称几何, z 无关) ✓
z_offset_+10um     u  | 0.34166   0.91997    std≫bias → pixel-lock 主导(noise=0,8相位欠平均)
z_jitter_pm10um    u  |-0.05023   0.08379    同上, 量级更小
runout_0.01pix/mm  u  |-0.20779   0.36929    真值 +0.025 被 pixel-lock 淹没(信号<噪声)
--- 框架校验(大 runout 越过 pixel-lock 地板)---
runout_1.0pix/mm   u  | 2.52538   0.00757    期望 sens·1.0=2.500 ✓(1% 内, 干净)
runout_1.0pix/mm   v  |-0.07327   0.44353    期望 0 ✓(pixel-lock ±内)
runout_0.5pix/mm   u  | 0.97751   0.23316    期望 1.25; 偏低=该幅值 sub-pix 位移未跨整像素→pixel-lock 未平均
```
**校验结论**: 框架对奇源以正确 sens 检出(runout 1.0→2.525≈2.5)。结构零项精确为 0。
偶-破对称项(z-offset 等)在 noise=0/8 相位下被 pixel-lock 淹没; 其**真系统项**需 MATLAB
+parfor 大样本(noise+多相位, 物理压制 pixel-lock)才能压到 <0.05 mrad 分辨——Octave 单线程做不到。

## 当前规格下的 θ σ_model 结论
用户测量装置规格: 靶标线缝公差 ±0.5μm(对称), Z 定位 ±10μm, runout/背景/M = 0。

**用户确认(2026-06, 决定已锁定):**
- Z 定位 ±10μm = **纯轴向**(无横向漂移/wobble) → 偶源 → θ σ_model ≈ 0。
- 台 runout: **假定远心洁净(=0)**, 作为**显式记录的假定**(非实测)。

逐项:
- 靶标公差 ±0.5μm → **结构零**(对称, z 无关)。
- Z ±10μm 纯轴向 → 偶源; 对对称靶标+各向同性 PSF, 真系统项 ≈0, 暴露的 pixel-lock 已在
  nominal U(θ)/κ_real 内 → 新增 σ_model ≈ 0。
- runout = 0(假定) → 0。

> ### ⇒ 结论: 本测量装置下 **θ σ_model ≈ 0**(可忽略)。
> θ 不确定度预算由 **Type-A 统计项**(noise + pixel-lock 跨相位散布, 已在 nominal
> U(θ) 中经 κ_real 验证诚实)主导; **模型误差不是限制因素**, 无需额外 σ_model 底。
>
> **挂钩假定**: 上述成立的前提是台**远心洁净(runout=0)**。runout 是唯一一阶 θ 驱动,
> 传递函数 `θ_runout[mrad] ≈ runout[μm/mm 对焦行程]`。一旦实测/规格给出非零 runout,
> 直接代入即得该预算行(框架已就绪, `job.stress.runout_*`)。

## 待办(需 MATLAB+parfor 或新规格)
1. 用 nominal 规模 MC(noise=20+多帧+30相位)跑 stress, 把 z-offset/z-jitter 真系统项压到 <0.05 mrad 量级确认 ≈0。
2. 拿到 runout/wobble 规格 → σ_model = sens·runout, 直接入预算。
3. (可选) 加**非对称 PSF(coma)** 旋钮以覆盖奇像差 σ_model。
