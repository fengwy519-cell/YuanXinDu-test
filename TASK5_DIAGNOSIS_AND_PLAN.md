# Task 5 复盘、诊断与下一步计划

> ⚠️ **历史存档（已超越）**：本文档的诊断结论与"Path B"计划已被后续工作覆盖并修正——
> 当时讨论的 coverage/κ/RMS|θ_fake| 等均经审计确认为 **θ-无关旁路量假象**（见 ERROR_LOG E1/E2/E5/E10/E13）。
> nominal 验证最终由 `reliability/mc/validate_nominal_deliverable.m`（真实交付物链路 `κ_θ_real≤1`）完成，
> 旧机器已退役删除。**当前结论以 [ERROR_LOG.md](./ERROR_LOG.md) 与 [PROJECT_SPEC.md](./PROJECT_SPEC.md) 为准。** 本文仅留作弯路记录。

> 本文档记录 Task 5 (Nominal Monte Carlo + coverage calibration) 在首次真实
> 全量跑 (用户本地 MATLAB+parfor, `small` preset, 1350 fits) 之后的复盘结论、
> 根因诊断、方向决策 (采纳 Path B) 和动手前的测试建议。
>
> **状态: 决策已定, 代码未改。** 下一个接手者按本文 §6 的"动手前两个探针"
> 先取证, 再按 §5 的 Step A-D 落地。
>
> 关联文件: [HANDOFF.md](./HANDOFF.md) §6 (Task 5), [CONTEXT.md](./CONTEXT.md) §6/§8。

---

## 0. TL;DR (给赶时间的人)

> **实测更新 (以 §2.3 为准)**: 下面 1-5 点写于探针前。探针实测 (§2.3) 对 A3/A4 与
> B3 的归因有**修正/确认**: A3/A4 偏置主因是 **max_iter=12 欠收敛 + 离散 phase**
> (非"随 |z| 增大的模型失配"; 充分收敛下偏置≈0, 失配仅抬高 σ_fit 残差底);
> B3 κ 大是 **outlier/多盆地** (非协方差公式 bug)。Path B 验收已落地 (Step A✓/B✓),
> **Step C 是否需要待 small MC 重跑定** (见 §8 进展)。

1. **MC 仿真器无辜, 统计 (`compute_mc_coverage`) 无辜。** 问题在 fit 侧, 但
   **不在最核心的质心位置定位** —— 那个是健康的 (干净亚像素点上精度
   0.0001-0.002 pix, σ_fit 完美校准 κ=1)。
2. 两个**机制不同**的边缘问题:
   - **A3/A4 三峰**: fit 前向模型保真度不足 (template aa=4 渲染 vs 仿真器
     oversample=10), 系统性、有界、随 |z| 增大。**这是 σ_model 该管的"模型
     失配", 不是 bug。**
   - **B3 重尾 (κ=35-55)**: `template_center_covariance` 的 Hessian/CRLB 在
     细单线弱可辨识特征上**系统性低估方差**。**这是唯一真正要"修算法"的点,
     且在协方差层 (Task 4), 不在位置层 (Task 3)。**
3. 验收指标错位: 我们把硬门卡在"单帧 coverage ∈ [0.63, 0.75]", 但交付物是
   θ 斜率的不确定度, 它只要求 **`chi2_red ≈ 1`** (κ 已按构造保证) + **零斜率
   sweep 不伪造 θ**。单帧高斯 coverage 是下游用不到的、且对非高斯误差先天
   不可能通过的指标。
4. **决策: 采纳 Path B** (承认模型失配, 纳入 σ_model; 改判定准则为 chi2 +
   零斜率; phase 改连续采样; B3 协方差单独修)。
5. **动手前先跑两个零成本探针** (§6), 用数据钉死"仿真器 vs 算法"的归属,
   再按 §5 改。

---

## 1. 背景: 三次跑的演变

| 跑次 | 配置 | 结果 | 学到什么 |
|---|---|---|---|
| 第 1 次 | σ_model=0.05 (cfg 默认占位) 参与 max | z≈0 处 cov→1.0 | σ_used 被 0.05 floor 顶死, 假高。floor 是生产保护, 不该进 nominal 验收。 |
| 第 2 次 | σ_model=0, σ_mc_floor=0 (裸 σ_fit) | cov=0.1-0.4, κ=3-45 | σ_fit 不含 cross-phase 系统偏差; κ 检测到低估。 |
| 第 3 次 | + post-κ self-validation | post-κ cov: A3/A4≈0.5, B3≈0.8 | **误差非高斯**: A3/A4 三峰, B3 重尾。κ 标量 inflation 救不了非高斯。 |
| 诊断 | phase-split (`task5_diagnose`) | 见 §2 | **两套不同病灶被分离。** |

每次的代码修复都已 commit (见 HANDOFF §10.4 之后的 5A-5D 系列), 本文不重复。

---

## 2. 诊断数据 (phase-split, 决定性证据)

`task5_diagnose('output/mc_nominal/records_20260528T163307.mat')` 输出的关键切片。
核心是看**每个 (pattern, z) 的 phase=0.50 行** (亚像素对称点, 无 pixel-locking
偏置) 和 `rat = phase_bias_spread / within_phase_std`。

### 2.1 A3/A4: phase=0.5 干净, 0.25/0.75 系统偏置 (pixel-locking)

```
A3 z=-0.5 ph=0.50:  bias=(+0.0001,-0.0003)  cov=(0.97,0.93)  κ=(1.00,1.00)   ← 完美
A3 z=0    ph=0.50:  bias=(+0.0001,+0.0000)  cov=(0.77,0.97)  κ=(1.00,1.00)   ← 完美
A4 z=±1.5 ph=0.50:  bias≈±0.002             cov=(1.00,1.00)  κ=(1.00,1.00)   ← 完美(略保守)

A4 ph=0.25 bias_u 随 z:  z=0→+0.013, z=±0.5→+0.05, z=±1.5→+0.135   (随|z|增大)
rat (A3/A4 全部): 2.7 ~ 24   (phase-bias 远大于 within-phase scatter)
```

**结论**:
- 在干净亚像素点, 质心精度 0.0001-0.002 pix, σ_fit 完美校准 → **核心定位算法健康**。
- bias 随 |z| 增大 (z=0 最小), **排除** mask 边缘 aa=4 锯齿 (那应 z=0 最锐时最糟);
  指向 **PSF 卷积后整体亚像素定心量化误差**, 大 PSF 放大。
- 这是 **fit 前向模型保真度** (template aa=4 ≠ 仿真器 oversample=10), 优化器本身
  无偏 —— 它正确地把"稍不准的模板"拟合上去了。

### 2.2 B3: phase-bias 不主导, Hessian 系统低估

```
B3 z=-0.5:  rat=(0.44,0.36)   ph=0.5 cov=(0.43,0.57)  κ=(11.6,7.8)
B3 z=0:     rat=(0.69,0.54)   ph=0.5 cov=(0.33,0.33)  κ=(54.9,35.3)   ← κ 爆表
B3 z=+0.5:  rat=(1.37,0.67)
三个 phase 的 std 都 ~0.03-0.04 pix (一致), bias≈0
```

**结论**:
- rat < 1 → phase-bias **不**主导, 与 A3/A4 机制**不同**。
- bias≈0 + std 跨 phase 一致 → 不是渲染失配。
- κ=35-55 意味着真实散布 ~0.03 pix, 而 Hessian 报 σ_fit ~0.0006 pix (小 ~50 倍)。
- 物理: B3 细单线, 目标函数在亚像素尺度浅而粗糙, 噪声把优化器推入不同局部盆地
  (真实散布大), 但收敛点曲率陡 (Hessian 报 σ 很小)。**CRLB/Hessian 在弱可辨识
  特征上系统低估方差。**
- 这是 `template_center_covariance` 层 (Task 4) 的问题, **是唯一真正要修算法的点**。
  当前 κ-inflation 是打补丁, 非根治。

---

## 2.3 探针实测结论 (2026-05-29, 用户 MATLAB + Octave 复核)

> §6 的两个探针已实现 (`reliability/probes/probe_inverse_crime.m` / `reliability/probes/probe_bootstrap_sigma.m`)
> 并跑出数据。结论对 §2.1 有**重要修正**, 对 §2.2 是**定量确认**。

### 探针 1 (inverse-crime, A3/A4): 失配偏置可忽略, §2.1 机制归因被修正

实测 (noise=0, 充分收敛 max_iter=30):

```
        cell            sim_os10 |bias|   ic_aa4 |bias|    sim σ_fit / ic σ_fit
A4 z=0   ph=0.25          0.0212           0.0134          0.0015 / 0.00043
A4 z=0.5 ph=0.25          0.0003           0.0002          0.0064 / 0.00008
A4 z=1.5 ph=0.25          0.0013           0.0002          0.0085 / 0.00026
A3 z=0   ph=0.25          0.0124           0.0109          0.00072/ 0.00016
A3 z=0.5/1.5 ph=0.25     ~0.0001          ~0.0001          ...
```

**关键发现 (修正 §2.1)**:
1. **没有复现 §2.1 的"bias 随 |z| 增大到 0.135"。** noise=0 + 充分收敛下, z≥0.5 处
   sim 与 ic 中心偏置**都 ≈ 0** (~0.0001-0.001 pix, 可忽略); z=0 处 sim≈ic≈0.01-0.02
   pix, **ic 也有** → 这是近焦亚像素共享底, **不是 aa4≠os10 模型失配**。
2. 失配的真实表现是**残差底 → σ_fit 抬高** (sim σ_fit 比 ic 大 ~10-30×), 协方差
   正确反映了它, 但中心估计**不偏** → 优化器无偏 (排除 H2 pixel-locking)。
3. **§2.1 原始-MC 的大偏置最可能来自 (a) |z|≥1 时 `run_single_mc_fit` 的
   `max_iter=12` 节流导致欠收敛, 和/或 (b) 有噪声下 phase-locking**, 而非根本性
   模型保真度偏置。(探针自动判读打印的 "ratio=0.389 / 介于两者之间" 是因为
   分子分母两个绝对值都极小, 比值无意义; 正确读法是"充分收敛下偏置可忽略"。)

**对计划的含义**: Step A 重跑应**取消 max_iter=12 节流** (或大幅放宽到充分收敛),
配合连续 phase 后, A3/A4 的"三峰偏置"很可能**大幅消失**。模型失配仍按 Path B
纳入 σ_model, 但量级远小于 §2.1 预想 (可能小到 σ_floor 级)。

### 探针 2 (bootstrap σ, B3): 重尾/多盆地主导, 确认 §2.2 方向并定量

实测 (B3 z=0, 60 seeds, noise=20; A4 z=0 作健康对照):

```
cell        empirical std   robust std(MAD)   Hessian σ    emp/Hess   emp/robust
B3 z=0 u      0.0339          0.00123           0.00078      43.3       27.5
B3 z=0 v      0.0213          0.00128           0.00078      27.2       16.6
A4 z=0 u      0.0083          0.00170           0.00219       3.8        4.9
B3 z=0 u-quantiles 5%/50%/95% = -0.038 / +0.000 / +0.075  (min/max ±0.1)
```

**关键发现 (确认 §2.2)**:
1. B3 `emp/Hess≈43` 确认协方差严重低估, 但 **`emp/robust≈27 (>>1)` → 重尾/多盆地
   主导**: 核心 (robust) 散布 0.0012 与 Hessian σ 0.0008 **仅差 ~1.5×**, κ=43 几乎
   **全由稀疏 outlier (多盆地逃逸) 撑起** (5%/95% 尾 ±0.04-0.08, 极值 ±0.1)。
2. A4 对照 `emp/Hess=3.8` (非 1): robust/Hessian≈0.77 (核心校准良好, Hessian 略
   保守), 但 `emp/robust=4.9` 说明 noise=20 下 **A4 也有较轻 outlier 尾** (普遍现象,
   B3 最严重)。

**对计划的含义 (定 Step C 方向)**: B3 **不是 `template_center_covariance` 公式 bug**
(核心 Hessian σ 与 robust 散布只差 1.5×), 而是 **outlier / 多盆地逃逸**。Step C 应走
**empirical/bootstrap σ 或 robust outlier 处理** (例如 MAD-based σ + outlier 计数 →
LowWeight/Reject 门), **而非修 Hessian 解析公式**。

### 一句话汇总

> 两个探针共同指向: **核心定位与 σ_fit 核心校准都是健康的**。A3/A4 的"三峰偏置"
> 很可能是**欠收敛 (max_iter=12) + 离散 phase 的合成假象** (Step A 充分收敛 + 连续
> phase 即可解, 失配量级远小于预想); B3 的 κ=43 是**少数 outlier (多盆地)**, 不是
> 公式错 (Step C 用 empirical/robust σ)。验收转 chi2+零斜率 (Step B) 的方向不变。

---

## 3. 分层定位 (问题归属)

| 层 | 组件 | 判定 | 证据 |
|---|---|---|---|
| 1 | MC 编排 (`build_mc_jobs`/`run_single_mc_fit`) | ✅ 无辜 | 调度而已; 1350/1350 success, 0 error |
| 2 | 统计 (`compute_mc_coverage`) | ✅ 无辜 | 合成高斯数据下 cov=0.683/κ=1 精确复现 (单测 T3/T7) |
| 3 | **质心位置定位** (NCC + varpro + LM) | ✅ **健康** | 干净点 0.0001-0.002 pix, κ=1 |
| 4 | **不确定度估计** (`template_center_covariance` σ_fit) | ⚠️ B3 真低估 | κ=55, Hessian 对细线不适用 |

**仿真器是"更精确的真值发生器" (oversample=10), 当 fit (aa=4) 与它不一致时,
该质疑 fit 的前向模型, 不是仿真器。**

---

## 4. 指标 / 判定准则的问题 (为什么"FAIL"是假警报)

1. **验收量错位**: 交付物是 θ 斜率不确定度。`compute_uncertainty_raw.m:53`
   显示 θ 不确定度来自 WLS 斜率标准误, WLS 用 σ_used 当权重。其有效性只要求
   **`chi2_red = mean((resid/σ_used)²) ≈ 1`** —— 这**恰是 κ 按构造保证的**
   (κ=sqrt(mean(r²)) ⟹ 缩放后 mean=1)。单帧 coverage=0.683 是高斯专属、下游
   用不到的额外性质。
2. **非高斯下 coverage 带先天不可过**: 零均值三峰分布, 没有任何 σ 能让 1σ 和
   2σ coverage 同时落进目标带 (σ 增大时 coverage 从 0.33 跳到 1.0, 0.683 是
   被跳过的点)。
3. **上界 0.75 惩罚"偏保守"(安全) 的 σ_used**: cov>0.75 表示 σ_used 偏大、
   偏保守, 计量上是**安全**的, 不该判 FAIL (B3 cov=0.83 被卡就是此例)。
4. **离散 3-phase 制造人为三峰**: 生产中亚像素位置连续; {0.25,0.5,0.75} 恰好
   把 pixel-locking 偏置最大处 (0.25/0.75) 和零点 (0.5) 各采 30 个, 几乎是
   "专门放大三峰假象", 不代表生产分布。
5. **`classify_nominal_acceptance` 与 critical-cell 门自相矛盾**: 前者把 B3
   判 LowWeight (可用降权), 后者判 FAIL (别推进)。同一数据两套结论。
6. **cov_2σ 列了没用**: HANDOFF §6.3 写了 cov_2σ∈[0.93,0.98] 但代码只检 1σ。

---

## 5. 决策: Path B 落地 (Step A-D)

> 用户已拍板 Path B (务实、符合物理规律: 承认模型失配纳入 σ_model, 改判定准则)。

### Step A — phase 改连续采样

- **为什么**: 消除人为三峰, 让标定基于生产代表分布 (亚像素位置连续)。
- **怎么改**: `build_mc_jobs` 每个 job 用 seed 派生连续 phase ∈ [0,1) (u/v 独立);
  矩阵改 100 seeds × 1 random phase = 100 samples/cell (原 90, 规模不增)。
- **预期**: A3/A4 三峰消失 → cov_1σ 趋近 0.683; σ_used 自然吸收 phase 散布。
  B3 依旧差 (Step A 不修 B3)。

### Step B — 验收指标改 "chi2 + 零斜率", 废单帧 coverage 上限

- **主门 (必过)**:
  - `chi2_red ∈ [0.8, 1.5]` (验证 κ 真在工作)
  - **simulated zero-slope check**: 跨 z 拟合 `u(z)=k·z+b`, 验 `|k_recovered|`
    对应 θ < 0.005 mrad (HANDOFF §8.2 的 nominal 门, 提前到此当真验收)
- **辅门 (看趋势, 不阻塞)**: cov_1σ ≥ 0.50, cov_2σ ≥ 0.85
- **取消 cov 上界 0.75** —— σ_used 偏保守是计量安全行为, 不惩罚 (符合物理/计量
  规律: 宁可保守不可冒进)。
- 同步修正 `classify_nominal_acceptance` 与 critical-cell 门的口径矛盾。

### Step C — B3 协方差单独调查 (唯一真 bug 候选)

> **探针2 结论 (§2.3) + 待定**: 探针2 已答 — B3 κ=43 是 **outlier/多盆地** (核心 robust
> 散布≈Hessian σ, 仅差 ~1.5×), **非公式 bug**。故方向 = empirical/robust σ + outlier 门,
> 而非修 Schur/σ_residual 公式。**且 Step C 是否要做本身待定**: Path B 新验收
> (chi2+zero-slope, κ-inflation 吸收散布) 下 B3 很可能直接过; **仅当 small MC 重跑显示
> B3 RMS|θ_fake| > 0.005 mrad 时才实现**。下方原候选 (1)-(3) 已被探针2 基本排除。

- 回 Task 4 看 `template_center_covariance` 在细单线上的 Schur complement /
  σ_residual 估计。候选: (1) analytic vs FD Jacobian 已知差 10.8% (HANDOFF
  §4.0.1), 单线方向更敏感; (2) varpro 的 nuisance 协方差未充分扣除;
  (3) σ_residual 漏因子 (B3 z=0 σ_fit≈0.0008 pix 物理上过小)。
- 先用探针 2 (§6) 确认是"公式 bug"还是"CRLB 本身不适用细线", 再决定修公式
  还是改用 bootstrap/empirical σ。

### Step D — 框架语义: 明确 σ_model 边界

> **已落实 (文档, Task 5E)**: HANDOFF §6.1/§7.1 措辞已更新 (Task 5 = 仿真器内部一致性
> + 交付物级 θ 门; Task 6 = 显式扰动 + per-cell σ_model 回填)。**关键修正**: 探针1 (§2.3)
> 表明充分收敛下 sim(os10)-vs-fit(aa4) 纯失配**中心偏置≈0** (仅抬 σ_fit 残差底),
> 故 σ_model **量级小**, 主要来自 Task 6 的真实扰动 (PSF/几何/背景), 不是 aa4≠os10。
> **决定: σ_model 暂维持 cfg 级保守默认 (`cfg.template_default_sigma_model_pix`),
> 不进 LUT schema**; per-cell σ_model 留 Task 6 量化时再加 LUT 字段 (同步 write/lookup/test)。

- 把"sim oversample=10 vs fit aa=4"的失配明确**纳入 σ_model** (原属 Task 6),
  在 LUT 以 `σ_mc_floor = std_pooled` 落地。
- **重画 Task 5 / Task 6 边界**: Task 5 = 当前仿真器对自身 fit 的内部一致性;
  Task 6 = 在 Task 5 LUT 之上加显式扰动 (PSF mismatch / 几何 / 背景 / 环境)。
- 同步更新 HANDOFF §6 (Task 5 目标) 和 §7 (Task 6 目标) 的措辞。

### 已定的两个执行细节

- **simulated zero-slope 用方案 (a)**: 改 `build_mc_jobs` 让 (pattern, phase,
  seed) 成为一条 "ray", **z 放内层循环**, 同 ray 跨 5 个 z 共享同一 noise/phase
  实现 (对应"同一次拍摄序列", 符合 telecentricity 实测语义)。**需要重跑 MC**
  (~18 min small)。方案 (b) (只对 per-(pattern,z) 均值拟斜率) 测不到 random
  noise 在 θ 上的方差贡献, 已弃用。
- **取消 cov 上界**: 已认可, 计量上不惩罚保守。

---

## 6. 动手前必做: 两个零成本探针 (不重跑 MC, ~2 min)

> 目的: 用数据**钉死**"仿真器 vs 算法"的归属, 让 Step A-D 的改动方向不靠猜。
> 这两个探针应在改任何生产代码前先写、先跑、先看结论。

### 探针 1 (A3/A4): inverse-crime 测试 `probe_inverse_crime.m`

- **做什么**: 对 A4 z=±1.5 phase=0.25 (bias 最大处), 分别用
  (i) 仿真器 oversample=10 渲染测试图, (ii) **与模板完全相同的 aa=4 + conv2**
  渲染测试图, 各 fit 一次, 对比 bias。
- **判读**:
  - (ii) 的 bias → 0: **100% 证明是 fit 模板 ≠ 真值形状的模型失配**, 且优化器
    无偏 → Step A (连续 phase) + σ_model 即可, 不必改优化器。
  - (ii) 的 bias 仍在: 是优化器/NCC 自身 pixel-locking → 需改优化器 (`ncc_initial_center`
    抛物面亚像素 / LM refine 力度)。
- **预期**: bias 大幅缩小 (倾向模型失配)。

### 探针 2 (B3): bootstrap σ vs Hessian σ `probe_bootstrap_sigma.m`

- **做什么**: B3 z=0 固定 phase, 跑 ~100 个 noise seed; 比较 (i) 经验
  std(u_fit) 与 (ii) Hessian 报的 median(σ_fit)。
- **判读**:
  - 经验 std ≫ Hessian σ (预期, 比值应 ~30-50, 印证 κ): 确认 covariance 低估。
    再细分: 若收敛点本身散布大 (多盆地) → CRLB 不适用细线, 改用 empirical/bootstrap
    σ; 若收敛点集中但 Hessian 仍报太小 → `template_center_covariance` 公式 bug。
  - 两者接近: 那 B3 的 κ 大另有原因 (需进一步查 NCC 失败率 / outlier)。
- **产出**: 决定 Step C 是"修公式"还是"换 σ 估计法"。

### 探针实现注意

- 探针是**一次性诊断脚本**, 放 `probe/` 或 `output/` 下, 不进 `code_test()` /
  `run_all_tests()` (它们不是回归测试)。
- 复用现有 `simulate_feature_patch` / `render_template_patch` / `fit_template_center`,
  不改生产代码。
- 探针 1 要能传 `opts` 让 render 用 aa=4 自渲染 (检查 `render_template_patch` 已支持
  `opts.aa_factor`, 见该文件 :39)。

---

## 7. 修改前测试 / 回归基线建议

1. **保住绿线**: 动 `build_mc_jobs` (Step A 改 phase / Step B 方案 a 改 z 内层
   循环) 会改变 job 展开顺序和 seed→job 映射。`test_mc_harness_smoke` 的 T3
   (seeds 严格递增) 和 T8 (确定性 bit-exact) 会受影响, **需同步更新断言**, 不是
   放松, 是按新设计重写期望值。
2. **`compute_mc_coverage` 不动**: 它是纯统计, Step A-D 不需要改它 (单测 T1-T10
   应保持全过)。新增的 chi2 / 零斜率验收逻辑写在**新函数** + `reliability/run_nominal_validation`
   驱动里, 不污染统计层。
3. **新增验收函数要有合成数据单测**: 比照 `test_apply_lut_calibration` 的风格,
   用已知斜率/已知 chi2 的合成 records 验 zero-slope 拟合和 chi2_red 计算公式,
   不依赖真实 fit (<5s)。
4. **LUT schema 若变**: 若 Step D 给 LUT 加 σ_model 字段, `write_template_uncertainty_lut`
   / `lookup_template_uncertainty_lut` / `test_template_uncertainty_lut_io` 三处
   schema 要同步 (注意 5C 已有的 21 字段 entry + cache mtime 失效逻辑)。
5. **重跑 MC 前先 smoke**: 改完 `build_mc_jobs` 先 `run_nominal_validation('smoke', ...)`
   (2 fits, Octave <1 min) 确认管线不崩, 再上 `small` (18 min)。
6. **禁 inv() 仍是硬规则**: Step C 若改协方差/加 bootstrap, `test_no_inv_usage`
   必须仍过。

---

## 8. 给下一个接手者的执行顺序

> **进展 (2026-05-29)**: 步骤 1-5 已完成 (探针✓→§2.3; Step A✓ commit d2ac326;
> Step B✓ commit ec0e747). **Step C (B3 协方差) 的必要性已变成"待 MC 重跑定":**
> 探针2 表明 B3 的 κ=43 是 outlier/多盆地 (核心 robust 散布≈Hessian σ), 而
> Path B 新验收已不要求单帧高斯 coverage —— κ-inflation 让 σ_used 吸收散布,
> chi2 按构造≈1, zero-slope 用 σ_used 加权. 故 **B3 很可能在 Step A+B 后直接过
> 新验收, 无需专门改协方差**. 正确做法: 先重跑 small MC (步骤 8) 看 B3 的
> RMS|θ_fake| 是否 <0.005; 若仍超, 再做 Step C (empirical/robust σ + outlier 门).
> 不要在未确认 B3 失败前提前实现 Step C (避免过度工程).

```
1. [✓] 读本文 + HANDOFF §6 + 看 output/mc_nominal/ 下的 records / coverage_post CSV
2. [✓] 写并跑探针 1 + 探针 2 (§6), 把结论补回本文 §2 末尾 (→ §2.3)
3. [✓] 据探针结论定稿 Step A-D (探针2: B3 走 empirical/robust σ 而非修公式)
4. [✓] Step A (build_mc_jobs 连续 phase + z 内层 ray, 取消 max_iter 节流) → smoke 单测✓
5. [✓] Step B (compute_theta_slope_acceptance: chi2 + zero-slope + 合成单测) → 改 task5 判定
6. [⏳ 待定] Step C (B3 协方差修复) → 仅当步骤 8 显示 B3 仍超 zero-slope 门时才做
7. [ ] Step D (σ_model 语义 + LUT schema + 文档措辞)
8. [ ] 重跑 small MC → 看新验收 (chi2≈1 + zero-slope RMS|θ_fake|<0.005 mrad) → 决定 Step C / 进 Task 6
```

**验收通过的新定义** (替代旧的单帧 coverage 门):
- `chi2_red ∈ [0.8, 1.5]` (per critical cell, κ 校准后)
- simulated zero-slope: 跨 z 拟合斜率对应 |θ_fake| < 0.005 mrad
- 辅助 (不阻塞): cov_1σ ≥ 0.50, cov_2σ ≥ 0.85, B3 的 κ 来源已查清

---

## 9. 一句话给管理层 / 自己

> **最核心的质心定位算法是健康的** (干净点 0.0001-0.002 pix)。当前的 FAIL 主要
> 是 (a) 用错了验收指标 (卡单帧高斯 coverage, 而非交付物 θ 的 chi2/零斜率),
> (b) 离散 phase 采样人为制造非高斯。真正要修算法的只有 B3 细线的协方差低估
> (Task 4 层)。方向已转向 Path B: 务实、按物理规律, 把模型失配归 σ_model,
> 验收对齐到 θ 层面。
