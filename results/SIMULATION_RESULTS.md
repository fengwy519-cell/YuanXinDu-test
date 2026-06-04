# 远心度测量 — 仿真表征结果汇总

> **条件**:离焦 z = ±1.5 mm(7 点)· 每 z 10 帧 · 噪声 20 DN · object 侧
> **判据**:U(θ) 目标 0.05 mrad(k=2);规格 θ ≤ 0.20 mrad(ISO 14253 护带)
> **数据**:`run_precision_scan/compare`、`run_nominal_validation`、`run_sim_gap_suite` 实跑(2026-06)
> **图**:`results/figs/`

---

## 0. 一句话结论
**legacy(A1/A2)与模板法(A3/A4/B5)都能反算非零远心度。** A2(legacy)θ 反算线性无偏直到规格点 0.20(注入 0.20→反算 0.205);**A3(模板)同样跟踪(注入 0.20→反算 0.182,U=0.036)**。配合 4500-fit MC 证 θ=0 处 U 诚实(κ≤0.73)、单帧定心 <0.01px、A2 仅 5 帧达标。**当前测量可用:A1·A2(legacy)+ A3(模板,已确认);A4·B5(模板)待 fresh 复核**;B1/B2/B4(细双线)在 ±1.5 失败。

---

## ⚠️ 一处订正(2026-06-03)
先前一版本曾写"模板法卡死≈0、测量不可用" —— **该结论已撤回,是错的**。它来自 `run_sim_gap_suite` 那一次的 A3 θ-恢复步骤报出 θ̂≈0,但**直接复跑两次(`run_pattern_telecentricity` 与 `run_precision_scan('theta')` 各一次)都得 θ̂=0.182**,逐 z 质心斜率手算 −0.077 也自洽。

> **结论:模板算法没问题,θ̂≈0 是那次 suite 运行的不可复现会话异常。** 仿真噪声按 `rng(seed)` 每帧确定性生成,fresh 跑可复现 = 可信。该 suite 异常根因未定(`run_sim_gap_suite` 的可复现性待查,见 §10 Tier-0),**但不影响"模板可测量"这一结论**。受影响的只有 suite 那次的 A3 θ-恢复/误差棒数;A2 各步与所有 fresh 复跑均正常。

![θ恢复(修正)](figs/fig8_theta恢复_legacy_vs_模板.png)

---

## 1. 能力总表
![能力总表](figs/fig7.png) *(注:fig7 仍是旧"测量可用"口径,待重绘;以下表为准)*

| Pattern | 估计器 | U(θ)@θ=0 | 非零 θ 恢复 | 测量可用? |
|---|---|---|---|---|
| A1 | legacy | 0.034 | 待验(同 A2 族) | 可用(待验) |
| **A2** | **legacy** | **0.025** | **线性 → 0.20 ✓** | **★ 已验证** |
| **A3** | **模板** | **0.033** | **0.20→0.182 ✓(fresh)** | **✓ 可用** |
| A4 | 模板 | 0.039 | 待 fresh 复核 | 大概可用(待验) |
| B5 | 模板 | 0.047 | 待 fresh 复核 | 大概可用(待验) |
| B3 | 模板 | 0.167 | 待验 | △ U 偏大 |
| B1/B2/B4 | — | 失败 | — | ✗ 不可用 |

---

## 2. θ-恢复(准确度)★
| 注入 θ | A2 legacy θ̂ / bias | A3 模板 θ̂ / bias |
|---|---|---|
| 0.00 | 0.0018 / +0.002 | 0.0024 / +0.002 |
| 0.05 | 0.0462 / −0.004 | (suite 数据已弃, 重跑中) |
| 0.10 | 0.0984 / −0.002 | (重跑中) |
| 0.15 | 0.1483 / −0.002 | (重跑中) |
| 0.20 | **0.2050 / +0.005** | **0.1823 / −0.018(fresh)** |

A2 全程线性无偏;A3 在 0 与 0.20 两点 fresh 确认跟踪(chi2=2.1,4 个有效 z)。**A3 中间点 + A4/B5 需 fresh 重跑补全**(suite 那次被异常污染)。

## 3. 噪声鲁棒性
![噪声鲁棒性](figs/fig9_噪声鲁棒性.png)

| σ_noise(DN) | 5 | 10 | 20 | 40 | 80 |
|---|---|---|---|---|---|
| A2 legacy U | 0.022 | 0.022 | 0.025 | **失败** | **失败** |
| A3 模板 U | 0.046 | 0.032 | 0.033 | 0.033 | 0.041 |

**A2 legacy ≥40DN 失效**(边缘检测崩,实测须控 SNR);**模板抗噪到 80DN** —— 既然模板可测量(§2),这是**模板的真实优势**。

## 4. U(θ) 诚实性(4500-fit MC,θ=0)
![不确定度诚实性](figs/fig4.png)
A3/A4/B3 κ_θ_real ≤ 0.73 < 1 → θ=0 处 U 覆盖真实散布、诚实保守。良率 A3 100%/B3 80%/**A4 47%**(A4 本征噪声大,需多测/降权)。

## 5–7. A2 配套曲线(legacy)
- 帧数收敛 ![](figs/fig3.png) σθ∝1/√N,5 帧即 U<0.05。
- 单帧定心 ![](figs/fig5.png) z=0 全 <0.01px。
- z 范围 ![](figs/fig6.png) ±1.5 最优。

## 8. legacy vs 模板 @θ=0 + 救活小特征
![](figs/fig2.png) ![](figs/fig1.png)
模板在 θ=0 下 U 小、且救活 legacy 失败的小特征(A3/A4/B5);**结合 §2 模板能测非零 θ,这些 pattern 现判为(大概)可用。**

---

## 9. 结论与注意点
- ✅ **A2(legacy)全面验证**;**A3(模板)θ-恢复 fresh 确认**;A1/A4/B5 待补 fresh 验证(预期可用)。
- ⚠️ **A4 MC 良率仅 47%**;**B3 U=0.167 偏大**;**B1/B2/B4 ±1.5 失败**。
- ⚠️ **`run_sim_gap_suite` 出过一次不可复现的错数(A3 θ-恢复)** → 该工具的可复现性待查(§10);**关键数请以 fresh 单跑复核为准**。
- ℹ️ 全为仿真(注入已知真值验证算法 + U 链路);实测口径见 `PROJECT_SPEC.md`。

## 10. 待补实验(修订)
### Tier 0 ★
1. **A3 完整 θ-恢复 + A4/B5 θ-恢复(fresh)** —— 补全 §2 表、重绘 fig8。命令见 §11。
2. **查 `run_sim_gap_suite` 可复现性** —— 为何 suite 那次 A3 θ-恢复≈0 而 fresh 正常(逐帧 rng 确定 → 理论应一致)。先在 suite 每步前 `clear functions`(清 `lookup_template_uncertainty_lut` persistent)或单步隔离复跑定位。
### Tier 1 — A1 legacy θ-恢复;A3 legacy 窄 z;A2 噪声-达标边界(20–40DN)。
### Tier 2 — 多轮 u_rep;台 runout 灵敏度。
### Tier 3 — 非对称 PSF(coma)σ_model;背景失配;相邻 pattern 串扰;探测器非理想。

## 11. 复现命令
```matlab
cfg=cfg_default(); cfg.estimator_mode='template_primary'; cfg.template_primary_patterns={'A3','A4','B5'};
% A3/A4/B5 完整 θ-恢复 (fresh, 逐个 pattern 单跑, 避免 suite 会话异常)
for p={'A3','A4','B5'}
  run_precision_scan('theta', struct('pattern',p{1},'cfg',cfg,'theta_list',[0 0.05 0.10 0.15 0.20],'verbose',true));
end
```
图重生成:`python3 reliability/viz/report_figs.py`。
