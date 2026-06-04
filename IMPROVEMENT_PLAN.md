# 改进计划 (IMPROVEMENT_PLAN)

> 冻结快照之后的下一步路线图。冻结分支见 §5。
> 权威结论:[results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md) · [ERROR_LOG.md](./ERROR_LOG.md)。

> **订正(2026-06-03)**:本计划早先版本的头号任务是"修模板 pixel-locking(测不出非零 θ)"——
> **该前提已撤回:模板法其实能反算非零远心度**(A3 fresh:0.20→0.182)。那个 θ̂≈0 是
> `run_sim_gap_suite` 一次**不可复现的会话异常**,非算法缺陷。故本计划头号任务改为
> **(a) fresh 补全 A3/A4/B5 的 θ-恢复;(b) 查清 suite 可复现性**。
> (分支名 `template-subpixel-antilock` 来自旧前提,已不准确,继续沿用即可。)

---

## 0. 冻结快照状态
- **测量可用 — 已验证**:**A2(legacy)** θ 反算线性无偏到 0.20,U=0.025,MC 证 U 诚实(κ≤0.73)。
- **测量可用 — fresh 确认**:**A3(模板)** θ 反算跟踪(0.20→0.182,U=0.036)。
- **大概可用 — 待 fresh 复核**:A1(legacy)、A4/B5(模板)。
- **不可用**:B1/B2/B4(细双线,±1.5 legacy 与模板均失败)。
- 代码:solve/(可独立打包)+ simulate/ + reliability/ 三层;19 项核心测试绿(MATLAB)。

---

## 1. ★ 头号任务

### 1.1 fresh 补全 θ-恢复(确立"可测量"的完整证据)
- A3/A4/B5 模板:注入 θ∈{0,0.05,0.10,0.15,0.20},**逐 pattern 单跑**(避开 suite 会话异常),确认斜率≈1、|bias|<0.01。
- A1 legacy:同上(补能力表"待验"格)。
- 产出:重绘 fig8(legacy + 模板完整曲线)、定稿能力总表。
- 命令见 SIMULATION_RESULTS §11。

### 1.2 查 `run_sim_gap_suite` 可复现性(为何 suite 出错数)★
- 现象:suite 那次 A3 θ-恢复全 ≈0;**fresh 单跑得 0.182**。仿真按 `rng(seed)` 每帧确定 → 理论上 suite 与 fresh 应 bit-once 一致,矛盾。
- 排查:① suite 每步前加 `clear functions`(清 `lookup_template_uncertainty_lut` 的 `persistent` 缓存)看是否复现;② 把 step5(A3 θ-恢复)单独在干净 session 跑,确认 fresh 正常;③ 若定位到 persistent/全局态泄漏 → 在 suite 步间显式重置。
- 这关系到 suite 全部数(噪声/误差棒)的可信度 —— 在用 suite 结论前必须查清。

### 1.3(若 1.1 发现某 pattern 真有小信号衰减)— 抗 locking 备选(暂不启动)
当前无证据需要;仅当 fresh θ-恢复显示某 pattern 增益<1 时才考虑(多相位抖动平均 / S-曲线去偏)。

---

## 2. 待补仿真实验(Tier 0–3)
- **Tier 0**:见 §1.1 / §1.2(θ-恢复补全 + suite 可复现性)。
- **Tier 1**:A3 legacy 窄 z 可用窗口;A2 噪声-达标边界(20–40DN 何处崩)。
- **Tier 2**:多轮 u_rep(N_round>1);台 runout 灵敏度(θ_runout=runout[μm/mm])。
- **Tier 3**:非对称 PSF(coma,奇像差→可真伪造 θ;当前各向同性高斯无法表达);背景失配 σ_model;相邻 pattern 串扰;探测器非理想。

---

## 3. 能力状态(冻结时)
| Pattern | 估计器 | U@θ=0 | 非零θ恢复 | 测量可用 |
|---|---|---|---|---|
| A1 | legacy | 0.034 | 待验 | 可用(待验) |
| A2 | legacy | 0.025 | 线性→0.20 ✓ | ★ 已验证 |
| A3 | 模板 | 0.033 | 0.20→0.182 ✓(fresh) | ✓ 可用 |
| A4/B5 | 模板 | 0.039/0.047 | 待 fresh 复核 | 大概可用 |
| B3 | 模板 | 0.167 | 待验 | △ U 偏大 |
| B1/B2/B4 | — | 失败 | — | ✗ |

---

## 4. 下一分支任务清单
1. **[Tier-0]** fresh 补全 A3/A4/B5/A1 的 θ-恢复 → 重绘 fig8 + 定稿能力表。
2. **[Tier-0]** 查 `run_sim_gap_suite` 会话异常根因,加步间状态重置。
3. **[Tier-1/2/3]** 按需补 legacy 窄 z / u_rep / runout / coma σ_model。

---

## 5. 冻结快照引用
- **冻结分支**:`claude/admiring-cerf-O6n4N`。
- **下一步分支**:`claude/template-subpixel-antilock`(从冻结点切出;名沿用旧前提)。
- 关键文档:`results/SIMULATION_RESULTS.md` · `solve/README.md` · `ERROR_LOG.md` · `HOW_TO_USE.md §7`。
