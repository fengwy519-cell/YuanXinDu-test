# 改进计划 (IMPROVEMENT_PLAN)

> 冻结快照之后的下一步路线图。冻结分支见 §5。
> 权威结论:[results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md) · [ERROR_LOG.md](./ERROR_LOG.md)。

> **订正历史(2026-06-04)**:本计划早先一版头号任务是"修模板 pixel-locking";
> 6-03 中途被错误地改成"模板已可测、转去补 θ-恢复 + 查 suite 可复现性"——
> **那次改写基于一个从未复现的 0.182,是错的**。现已**恢复**:模板法确实
> pixel-locking、在规格量级(0.20mrad→0.12px)测不出非零 θ(三源 + 机理实验坐实,
> 见 SIMULATION_RESULTS §2)。**没有 suite bug**(当时的 ≈0 是对的)。
> 故头号任务回到 **(a) 修模板抗 locking,(b) 把 legacy 固化为唯一可测路径**。
> (分支名 `template-subpixel-antilock` 与此一致。)

---

## 0. 冻结快照状态(订正)
- **测量可用 — 已验证**:**A2(legacy)** θ 反算线性无偏到 0.20,U=0.025,MC 证 U 诚实(κ≤0.73)。
- **测量可用 — 待验**:A1(legacy,同族,预期可用)。
- **不可用 — pixel-locking 低估**:A3/A4/B5(模板,注入 0.20→反算 ≈0)。**U 小但测不准非零 θ**。
- **不可用 — 失败**:B1/B2/B4(细双线,±1.5 legacy 与模板均 qc=0)。
- 代码:solve/(可独立打包)+ simulate/ + reliability/ 三层;19 项核心测试绿(MATLAB)。

---

## 1. ★ 头号任务

### 1.1 ★ 头号任务:A3 候选修复的**全链路复核**(机理已定位,修复待闭环)
**机理已判明 = H2**:真极小可复现(初值放真值 → 两 solver 都 gain≈1.00),失效只是优化器从
整数像素初值没迈到亚像素真极小(lsqnonlin `iter1/exitflag4`;LM 仅 0.81)。**抗锯齿 aa 无效**(排除 H1)。
- **候选修复已实现(commit `5ae4200`)**:coarse→fine —— 模板初值播种到 **legacy 质心** + 跳过 NCC + `template_solver='lm'`。
  隔离验证 A3 **0.13→0.97**(方向对);但**全链路仅一次单 seed(0.20→0.182,gain≈0.85,偏小 10–15%),不构成达标依据**。
- **★ 头号待办 = A3 全链路复核闭环**:跑 **`reliability/run_template_fix_review.m`**(MATLAB,多 seed × 多 θ 全链路 +
  legacy/原始对照 + 种子移动量诊断 + PASS/FAIL 放行判据),确认能否**稳定、接近真值**(0.20 处 gain≈1、|bias|<0.01、跨 seed std<0.02);
  **PASS 且归档前 A3 不放行,当前可放行路径仍仅 legacy A1/A2**。机理见 [docs/pixel_locking_fix.md](./docs/pixel_locking_fix.md)。
- **待办 A4/B5**(legacy 失败 → 无 seed → 仍锁):需 **legacy-无关的亚像素初值** ——
  (a) 强度质心/重心粗定位做 seed;(b) LM 多起点 {0,±0.25,±0.5}px 取最优;(c) 自迭代 continuation。
  各自用 `probe_template_pixel_locking` 重跑增益曲线验收(0.20 处 gain≈1、|bias|<0.01)。

### 1.2 巩固 legacy(当前已验可测路径)
- **A1 legacy θ-恢复** ✓ 已验(0.20→0.208,gain≈1,U=0.032 达标;EXP-D)。
- **A3 legacy 窄 z(±0.5)** 能否反算(小特征 legacy 的可用窗口;legacy 无 locking,但小特征边缘弱)。
- **A2 噪声-达标边界**细化(20–40DN 之间何处崩)。

---

## 2. 待补仿真实验(Tier 0–3)
- **Tier 0**:§1.1(抗 locking 验证)+ A4/B5 模板单独 θ-恢复(确认同 A3)。
- **Tier 1**:§1.2(A1 legacy θ-恢复 / A3 legacy 窄 z / A2 噪声边界)。
- **Tier 2**:多轮 u_rep(N_round>1);台 runout 灵敏度(θ_runout=runout[μm/mm])。
- **Tier 3**:非对称 PSF(coma,奇像差→可真伪造 θ;当前各向同性高斯无法表达);背景失配 σ_model;相邻 pattern 串扰;探测器非理想。

---

## 3. 能力状态(冻结时,订正)
| Pattern | 估计器 | U@θ=0 | 非零θ恢复 | 测量可用 |
|---|---|---|---|---|
| A1 | legacy | 0.034 | 待验(同族) | 可用(待验) |
| A2 | legacy | 0.025 | 线性→0.20 ✓ | ★ 已验证 |
| A3 | 模板 | 0.033 | 0.20→0.008(locking) | ✗ 低估 |
| A4/B5 | 模板 | 0.039/0.047 | 推定同 A3 | ✗ 低估(待复核) |
| B3 | 模板 | 0.167 | 推定同 A3 | ✗(且 U 大) |
| B1/B2/B4 | — | 失败 | — | ✗ |

---

## 4. 下一分支任务清单
1. **[Tier-0 ★]** **A3 候选修复全链路复核闭环**:多 seed 全链路 θ-恢复,确认稳定+接近真值才放行;闭环前 A3 不放行(当前可放行仅 legacy A1/A2)。
2. **[Tier-0]** A4/B5 模板单独 θ-恢复(确认同 A3);若整体救不动,正式收口为 legacy-only。
3. **[Tier-1]** A1 legacy θ-恢复;A3 legacy 窄 z;A2 噪声边界。
4. **[Tier-2/3]** u_rep / runout / coma σ_model 等。

---

## σ_model(Type-B 模型误差)— 原 TASK6 核心(详档归档于 docs/archive/TASK6_SIGMA_MODEL.md)

**核心结构发现:θ 只对「奇-in-z」质心运动敏感。** θ 由对称 z 栅格上的质心斜率定义 → 任何使
质心随 z 做**偶函数**移动的扰动在斜率上**精确抵消**(奇×偶 在对称栅格求和=0)。据此分三层:

| 层 | 扰动 | θ σ_model |
|---|---|---|
| 结构零 | 靶标线缝公差(对称)、z-scale 误差 | **精确 0**(探针实测 0.00000) |
| 偶-破对称 | z-offset(对焦零点失准)、z-jitter | 相位平均后 ≈0(暴露的 pixel-lock 已在 nominal U/κ_real 内) |
| **奇源** | **台 runout**(横向∝z)、coma 等奇像差 | **sens·幅值**(唯一一阶驱动) |

**本装置结论:θ σ_model ≈ 0**(对称靶 / 纯轴向 Z / runout 假定 0)。θ 预算由 Type-A 统计项主导。
- **挂钩假定**:台**远心洁净(runout=0)**。传递函数 `θ_runout[mrad] ≈ runout[μm/mm 对焦行程]`;
  一旦实测/规格给出非零 runout,直接代入 `job.stress.runout_*` 即得该预算行。
- 框架就绪:`build_stress_params` / `run_sigma_model_probe`(default-off → bit-exact)。
- **待办**:① 大样本 MC(noise+多帧+30相位)把 z-offset/z-jitter 真系统项压到 <0.05mrad 确认 ≈0;
  ② 拿 runout/wobble 规格 → σ_model=sens·runout 入预算;③(可选)加非对称 PSF(coma)旋钮覆盖奇像差。

---

## 5. 冻结快照引用
- **冻结分支**:`claude/admiring-cerf-O6n4N`。
- **下一步分支**:`claude/template-subpixel-antilock`(从冻结点切出;名与"抗 locking"任务一致)。
- 关键文档:`results/SIMULATION_RESULTS.md` · `solve/README.md` · `ERROR_LOG.md` · `HOW_TO_USE.md §7`。
