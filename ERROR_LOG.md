# 错误日志 / 审计记录 (ERROR_LOG)

> 本文件以数学/统计/计量的严谨视角，记录项目（尤其 Task 4–5E）在框架、算法、统计
> 推断上的**错误、逻辑缺陷、疏漏与误判**，含根因、证据、状态、修复或建议。
> 目的：让后续开发避免重蹈，并为框架修正（见 [PROJECT_SPEC.md](./PROJECT_SPEC.md)）提供依据。
>
> 严重度：CRIT(根本性/会导致结论错误) · HIGH(显著) · MED(中) · LOW(轻/运维) · DOC(文档)。
> 状态：OPEN(待处理) · FIXED(已修) · MITIGATED(已缓解/绕过) · WONTFIX(确认不修) · INSIGHT(认知更正，非代码bug)。

---

## 0. 一句话总结

Task 5 把不确定度校准建立在**与交付物实际链路脱节**的量（`fit_template_center` 的 per-frame
`σ_used`）上，且其核心统计量（`chi2_red`、`κ`）**同义反复**；由此衍生出一连串在错误层面
打转的判定门（单帧 coverage→RMS 阈值→κ_θ）。根因是：**nominal MC 没有验证交付物真正
报告的 θ 不确定度 U(θ)（由 `per_zpoint`+`per_feature_round` 产生），而是验证了一个旁路量。**
修正方向：让 nominal MC 跑**真实交付物链路**，验证「无偏 + U(θ) 诚实(θ层 coverage)」。

> **2026-05-30 探针定论 (`probe_phase_systematic`，实测 4500-run records)**：上述"旁路量"本质已查清——
> nominal MC 的 κ_θ(=5–21) 与单帧 coverage κ(=5–46) 测的是**相位相关的 EVEN-in-z 质心 bias**
> (pixel-locking)。该 bias 偶对称 ⟹ 对 θ 斜率贡献≈0（实测 `kth_OLS≈1.1`, `odd/flr≈0.9`）。
> κ_θ 巨大纯属 **umu 噪声权重把偶 bias 投影成假斜率**的估计器假象：换对称(OLS)权重后跨相位 θ
> 散布从 0.05–0.09 **塌缩到 0.006–0.020 mrad**（≪ u_target 0.025）。**算法本身健康、远心度反算
> 稳健**（见 E13）；κ_θ/coverage 这套指标本身被偶 bias 污染、不可作验收门。两个 FAIL（无偏 + κ_θ）
> 都是假象。

---

## 1. CRIT 级（根本性，会导致结论错误）

### E1 [CRIT, RETIRED(§6 清理已落地)] nominal MC 验证的不确定度 ≠ 交付物报告的不确定度
> **已解决**：旁路量机器(`compute_mc_coverage`/`apply_lut_calibration`/`write_template_uncertainty_lut`/`classify_nominal_acceptance`/`compute_theta_slope_acceptance`/`task5_diagnose`)已删除；nominal 验收改由 `reliability/mc/validate_nominal_deliverable.m` 跑**真实** `per_zpoint`→`per_feature_round` per-phase，核 `κ_θ_real=std(θ̂)/mean(交付物 U_kx)≤1`。下方为历史记录。
**现象/证据**：
- 交付物的 θ 标准不确定度链路（读 `per_zpoint.m` / `per_feature_round.m`）：
  - per z：`σ_mean_wls = max(σ_repeat, σ_fit)/√N_eff`，其中 `σ_repeat=std(帧)/√N_eff`（Type A 经验帧散布），`σ_fit=RMS(per-frame σ)/√N_eff`；
  - over z：`wls_qr_fit` → `u_kx = WLS_SE(σ_mean_wls) × √max(1,chi2_red)`（含 external scatter scaling）；
  - → `U(θ)=sens·u_kx`（再 k=2 / RSS stage/rep/model，见 `compute_uncertainty_raw`）。
- Task 5 校准的是 `fit_template_center` 的 **per-frame `σ_used`**（经 `compute_mc_coverage` 的 κ 调），
  并以 per-(pattern,z) **跨相位池化**残差定义 κ。
- **二者不是同一个量**：交付物用 `σ_used` 仅作 per-z 的 `σ_fit` 分量、且在**单测量内(within-phase)**
  使用，还要与 `σ_repeat` 取 max、再被 WLS 的 `√chi2_red` 缩放；而 κ 是按**跨相位**池化定的。
**根因**：Task 4B/5 在 `fit_template_center` 的 `σ_used` 上孤立地做校准，没接到 `per_zpoint`→`per_feature_round`
的真实 U(θ) 链路上。
**后果**：coverage/κ/σ_mc_floor/LUT 这套机器校准的是一个**交付物 θ-不确定度并不直接消费**的旁路量；
nominal「验收」实际没验证交付物会报告的 U(θ) 是否诚实。
**修复方向**：nominal MC 直接跑 `per_zpoint`+`per_feature_round`，对**它输出的 U(θ)** 做 θ 层 coverage 验证（见 §6 修正框架 / PROJECT_SPEC）。

### E2 [CRIT, RETIRED(§6 清理已落地)] `chi2_red`/`κ` 门同义反复 (tautological)
> **已解决**：同义反复的 `compute_mc_coverage` κ 已删除（见 E1）。下方为历史记录。
**现象**：`compute_mc_coverage` 定义 `κ = max(1, √(mean(r²)))`，则 post-κ 的 `chi2_red = mean(r²)/κ² ≡ 1`（κ>1 时）。
**证据**：4500-run 所有 critical cell `chi2_red`=0.96–1.00（被构造成 1）。
**后果**：「chi2≈1 → κ 在工作」是循环论证，验证不了任何东西；它**唯一**非平凡作用是抓 κ=1 clamp 且 `chi2<lo` 的「σ_fit 过保守」cell（本项目未出现）。
**状态**：已在 `compute_theta_slope_acceptance` 把 chi2 降为 AUX 并注释「同义反复」。但**整套 coverage 校准仍以此为基**（E1 的一部分）。
**注**：交付物 `wls_qr_fit` 里的 `chi2_red` 是**另一个** chi2（单测量内、跨 z 的线性拟合优度），**非**同义反复、是有意义的；勿与 `compute_mc_coverage` 的混淆。

### E3 [CRIT, FIXED] σ_used 的 N_frame 解析折算在数学上错误（commit 8d52e6c）
**现象**：用 `σ_used`(=κ·σ_fit，跨相位池化散布) 当「每帧噪声」做 `rms_Nframe²=sys²+σ_used²/N` 折算。
**铁证**：A4 折算后 `rmsNf=0.0395 > 单帧 rms1f=0.0332`——帧平均居然增大散布，物理上不可能。
**根因**：把**跨相位池化散布**当成**同相位每帧随机噪声**（前者 ≫ 后者，含 phase-locking 系统项）。
**修复**：改为**多帧 MC**（每 z 真拍 N_frame 帧、先帧平均再拟斜率，直接测量，无 σ 代理）——commit b55632a。

---

## 2. HIGH 级

### E4 [HIGH, OPEN] zero-slope「RMS ≤ 孤立阈值」门欠定且冗余
**现象**：先后用 0.005、0.025 当 `RMS|θ_fake|` 硬门，均无法严格定值。
**根因**：θ 的**绝对预算**判定属于交付物 U(θ)（含 stage/rep/model 全项，下游 Task 7）；nominal 单拎一个 RMS 阈值，其「正确值」依赖尚未核算的全预算分配 → 欠定。且在 chi2≈1 下，`RMS|θ_fake|` ≈ 交付物 u(θ)，与下游判定**冗余**。
**教训**：这是「未经核算直接给门」的来源（用户两次叫停）。**绝对阈值不该在 nominal 层孤立设定。**

### E5 [HIGH, 权重不一致已 FIXED(最小修); 接真实链路仍属 §6] `κ_θ` 实现与交付物链路不一致 → κ_θ 值不可靠
**现象**：`compute_theta_slope_acceptance` 里
- θ_fake 斜率用 **`σ_used`(κ-inflated) 权重**：`local_wls_slope(z, ubar, 1./sbu.²)`；
- `U_wp` 的 SE 用 **`σ_wz`(within-phase 帧 std) 权重**：`local_wls_slope_se(z, σ_wz/√n)`。
  **两者权重不一致** → `κ_θ = std(θ_fake)/U_wp` 不是「同一估计量的实测散布÷解析SE」，不可直接解释。
- 且 `U_wp` 漏了交付物的 `max(σ_repeat,σ_fit)` 与 `√max(1,chi2_red)` 外缩放。
**后果**：4500-run 得 `κ_θ=1.4–2.3` 并据此说「均匀 phase-locking systematic / 需 σ_model」——**此结论不牢靠**，部分是实现不一致的假象。
**修复方向**：κ_θ 必须基于**交付物自己报告的 u(θ)**（即跑真实 `per_feature_round` 拿 `u_kx`），实测 std(θ̂) ÷ 报告 u(θ)，权重天然一致。
**本轮加深（全代码审计，逐行复核 `compute_theta_slope_acceptance`）**：
- **范围限定**：WLS 斜率对任何**与噪声无关**的权重都**无偏**，偶对称 fit-bias 投影到斜率≈0（E6）→ `unbiased_pass`(无偏门) 对 E5 **稳健**；**E5 只污染 `κ_θ` 这一门**，不波及无偏判定。
- **单测 T1 结构上无法暴露 E5**：`test_theta_slope_acceptance` 的 `mk_dataset('noise')` 用 **z-无关**的 `σ_used` 与帧散布 → 斜率权重 `1/sbu²` 与 U_wp 权重 `1/umu²` 在 z 上**都退化为均匀 → 二者重合 → κ_θ≡1 by construction**。E5 仅在 `σ_used(z)` 与 `umu(z)` 的 **z-形状不同**（真实 PSF 模糊 fit，σ_used∝κσ_fit 随 |z| 增、umu 是经验帧散布另一形状）时才显现 → **单测在此点给了假信心**。
- **最小修**（若暂不做 §6 重构）：把帧平均斜率 `k_x_avg` 也用 `1/umu²`(within-phase) 权重（与 U_wp 一致）→ 纯噪声下 κ_θ→1，cross-phase systematic 下 κ_θ>1，恢复可解释性。**根治**仍是 §6 接真实 `per_feature_round`。
- **脆点**：单帧（`n_frames=1`）时 `umu=NaN` → `max(eps,NaN)=eps` → `κ_θ=u_alg/eps` 爆大 → 必然 fail（fail-safe 但脆）；κ_θ 门要求 `n_frames≥2`，已在 verdict.reason 注明。
- **死字段**：`make_empty_pattern_theta` 声明 `rms_mag_mrad` 但循环内从未赋值（恒 NaN，无害）。

**最小修已落地（commit 见 git；权重一致性这一项 FIXED）**：
- 改动：`compute_theta_slope_acceptance` 帧平均斜率 `k_avg` 改用 `consistent_slope_weights(umu,sbu)` —— umu 全有限时用 `1/umu²`（与 `U_wp` 同权重），单帧回退 `1/σ_used²`（保 bias 门 + T6 单帧 WLS 降权行为）。
- **实证（合成数据，z-变噪声 sn=[.04,.008,.004,.008,.04] U形 + flat σ_used=.01）**：旧权重 `κ_θ=1.77`（纯噪声却 ≠1，正是 4500-run 的 1.4–2.3 假象之源）；修后 `κ_θ=1.07`（诚实 ≈1）。
- **新增回归单测 T8**（`test_theta_slope_acceptance`）：z-变噪声 + 失配 flat σ_used 下断言 `κ_θ<1.5` —— 旧码(1.77)会 FAIL、修后(1.04)PASS；填补"T1 因 z-无关 σ 无法暴露 E5"的盲区。T1–T8 全过。
- **未触及**：无偏门(WLS 斜率对任何噪声无关权重无偏，umu⊥ubar 高斯 mean⊥std)、单帧路径、交付物链路。**残留 §6**：κ_θ 真正应基于交付物 `per_feature_round` 自报的 `u(θ)`（最小修让 κ_θ 自洽可解释，但仍是 MC 内部重实现；接回真实链路属 E1/§6 重构）。

---

## 3. MED 级（含认知更正）

### E6 [MED, INSIGHT→CONFIRMED] PSF 偶对称 ⟹ 对称 z 扫描下系统性 θ 斜率应 ≈ 0
**依据**：`compute_psf_sigma` 用 `|z|`，PSF 在 ±z 完全相同（偶函数）。质心 bias `b(phase, z)=b(phase,|z|)` 是 z 的**偶函数**；对**对称** z 扫描 `z=[-1.5,-.5,0,.5,1.5]`，偶函数的最小二乘斜率 = Σz·b/Σz² = 0（奇×偶在对称区间求和=0）。
**推论**：truth=0 时的 `θ_fake` **理论上应主要是随机噪声**（随帧/轮平均可缩），系统性伪斜率 ≈ 0。
**与既有叙事的冲突**：诊断 §2.1 与我的 κ_θ 都声称存在「随 |z| 增大/phase-locking 的系统性」——**与此对称性矛盾**。实测 `mean θ_fake ≈ 0.002 mrad`（很小）支持「基本无偏」；而 κ_θ>1 很可能是 E5 的实现假象，**不是真实系统性**。
**已证实 (E13 探针)**：对称权重(OLS)斜率的 `kth_OLS≈1.1`、odd 分量 `odd/flr≈0.9`（在噪声底）——质心 bias 严格偶对称、θ 斜率确无系统项。**E6 从推论升为实测定论。**「需 σ_model 覆盖 phase-locking」的旧结论**作废**。

### E13 [HIGH→RESOLVED(诊断), INSIGHT] κ_θ/coverage 被相位相关 EVEN-in-z bias 污染；算法实为健康（探针定论）
**触发**：`run_nominal_validation('small')`(E5 修复后) 给 κ_θ=5–21（A4 最坏 21.5），远超预期的 ~1；单帧 coverage κ=5–46。两 PRIMARY 门(无偏 + κ_θ)皆 FAIL。
**诊断**（`probe_phase_systematic`，在已存 4500-run records 上做 even/odd-in-z 分解 + 三种权重重算斜率，不重拟合）：

| pat·ax | ualg_umu(当前) | ualg_ols(对称) | kth_OLS | odd/flr |
|---|---|---|---|---|
| A3 u/v | .0521/.0360 | **.0076/.0058** | 1.14/1.12 | .85/.93 |
| A4 u/v | .0900/.0845 | **.0072/.0069** | 1.18/1.15 | .98/.86 |
| B3 u/v | .0565/.0628 | **.0196/.0169** | 1.22/1.17 | .84/.91 |

**机制（定论）**：质心 bias 是**相位相关但 EVEN-in-z** 的 pixel-locking（小特征更重，A4>A3>B3 与像素数反相关）。偶 bias 对 θ 斜率贡献=0（E6），但
- **κ_θ 假象**：`u_alg`(跨相位散布) 用 **umu(每 z 帧 std，~47% 噪声)** 加权 → 噪声权重不对称把偶 bias 投影成假斜率，而 `U_wp`(相位内 SE)看不到该偶 bias（相位内 bias 对各帧恒定）→ κ_θ=u_alg/U_wp 被撑大。换对称(OLS)权重后 `kth_OLS≈1`、`u_alg` 塌缩 **3–12×**（A4 12.5×）。
- **单帧 coverage κ 假象**：per-frame `e/σ_fit` 含偶 bias 的跨相位散布，远大于 Hessian σ_fit → κ 大，但同属 θ-无关量。
- **无偏 FAIL 假象**：`bias_θ` 标准误=u_alg/√30≈0.01–0.016 ≫ 门 0.005；各 |bias_θ| 实在 ~1σ 采样误差内（见 E6）。
**真实结论**：**对称权重下跨相位 θ 复现性 = 0.006–0.020 mrad(k=1) ≪ u_target 0.025、≪≪ spec 0.20。算法健康、远心度反算稳健。** e2e（A2 注入 0.10→反算 0.0982, U=0.02, PASS）一致印证。
**对指标/门的含义**：
1. **umu-加权 κ_θ 本身不可作验收门**——被相位相关偶 bias 污染（连 E5 最小修也没根治：E5 只统一了分子分母权重，偶 bias 仍只进分子的跨相位散布、不进分母的相位内 SE）。**θ 斜率/SE 应用对称(OLS 或按 |z−z_focus| 池化平滑)权重**——噪声偶对称 ⟹ 权重也该偶对称。
2. **per-frame coverage κ / LUT 这套 (E1/E2/E10) 测的是 θ-无关的偶 bias，应退役**（与 §6 一致）。
**§6 已证实 (`probe_real_deliverable_per_phase`，真实 4500-run records 过 per_zpoint→per_feature_round per-phase)**：

| pat·ax | n_ok/n_fail | std_θ̂ | mean_U_kx | bias | **κ_θ_real** | chi2_red |
|---|---|---|---|---|---|---|
| A3 u/v | 30/0 | .031/.028 | .046/.047 | ~0 | **0.68/0.60** | 117/126 |
| A4 u/v | **16/14** | .014/.030 | .058/.044 | ~0 | **0.25/0.67** | 45/28 |
| B3 u/v | 27/3 | .032/.021 | .047/.040 | ~0 | **0.68/0.54** | 123/130 |

**结论**：`κ_θ_real=0.25–0.68 全部 <1` ⟹ **交付物报告的 U(θ) 比真实跨相位散布还大，诚实偏保守、绝不低估**。κ_θ=21 警报至此**彻底定性为脚手架旁路量假象**——交付物 `√chi2_red` 外缩放(偶 bias 进残差→chi2_red=28–262→u_kx 放大)自动吸收了偶 bias。**算法(无偏 E6)+ 交付物 U(诚实 §6) 双背书完成；三层验证(链路§7→无偏 E6/E13→U诚实§6)全通过。**
**但暴露一个真实性能代价(非正确性 bug)**：偶 bias(pixel-locking)幅度大 → (1) U 经 chi2 撑到 ~0.04–0.06 mrad(k=1, ~0.08–0.12 k=2)，虽 <0.20 规格但吃预算(理论真实散布仅 ~0.007–0.02，见探针 OLS)；(2) **A4(最小特征)47% 相位被 per_feature_round 残差 QC(rms>0.10)拒**(A3 0%、B3 10%)。即 **A4 边缘可用、U 偏保守；A3/B3 稳健**。算法能自标坏 case(QC fail)，安全。**减小 pixel-locking → 收紧 U + 提 A4 良率，属 Task 6+ 改进目标，非 blocker。**
**对验收门的最终认识**：真正的验收量是**交付物自报 U(θ) 是否覆盖真实散布(κ_θ_real)**，而非 MC 重实现的 umu-κ_θ。后者(及 per-frame coverage κ/LUT, E1/E2/E10)测 θ-无关偶 bias，应退役。

**pixel-locking 根因实验定论 (`probe_template_aa`，MATLAB 真实管线, noise-free, A3/A4×8相位×5z×aa∈{4,8,16})**：

| pat | curv_rms_u (aa4→8→16) | curv_max (aa4→8→16) | peak_bias |
|---|---|---|---|
| A4 | .0031→.0027→.0026 | .0070→.0062→.0046 | .0077→.0063→.0061 |
| A3 | .0047→**.0021**→.0037 | .0206→**.0054**→.0113 | .0138→**.0052**→.0081 |

- **偶 bias 绝对值小**：curv ~0.002–0.006 pix, peak ≤0.014 pix（比先前估的 0.02–0.05 小一个量级）。它在 MC 制造 chi2=45–262 是因**单帧 σ_fit 极小**(拟合很准)，小 bias 相对它显巨大。
- **aa 救不了且非单调**：A4 仅降 ~1.3×；A3 **aa=8 最优**(peak 2.6×↓)、**aa=16 反弹**。⟹ 偶 bias 是**模板 aa vs 仿真 oversample=10 的离散失配**，在 aa≈8–10 最小，非"越细越好"。提高 aa 收益有限/非单调、慢 aa²。
- **A4 47% QC-fail 真凶≠偶 bias**：A3/A4 偶 bias 量级相近，但 §6 A4 fail 47%/A3 0% —— 差异来自 **A4 最小→单帧质心最噪(小特征本征)**，非渲染可修。
**决策(实测驱动, 用户授权弃 A4)**：
1. **模板 aa 保持 4**(不改默认)：偶 bias 已小、aa 收益有限非单调、代价 4–16×；交付物 `√chi2` 缩放已诚实覆盖残余(§6 κθ_real<1)。aa 旋钮保留代码备查(默认 bit-exact)。
2. **弃用 A4**：最小/最噪/最 marginal；用 A1/A2/A3 + B 类。正式落地 = Task 6 pattern-z acceptance 表判 A4 Reject。
**E13 闭环；pixel-locking 是小且被交付物正确处理的效应，非 blocker。nominal 三层验证(链路§7→无偏 E6→U诚实§6→根因实验)全部完成。**

### E7 [MED, FIXED] `max_iter=12` 节流造成大 |z| 欠收敛假象
**现象**：`run_single_mc_fit`（Step A 前）对 |z|≥1 限 LM 12 迭代 → 大离焦欠收敛 → 假性「随 |z| 增长的偏置」，被误判为模型失配（诊断 §2.1）。
**修复**：Step A 取消节流（探针1 §2.3 取证）。代价：大 |z| fit 变慢（见 E8）。

### E8 [MED→LOW, OPEN] 取消节流后大 |z| fit 偏慢 + 4500-run 15h 异常
**现象**：4500-run `per_fit_mean=97s`、单帧 max=14h、总 15h。前次 1500-run 仅 5.9s/fit。
**判断**：单帧 14h 是机器层 stall（夜跑/休眠/换页），**非算法**（4500 全成功/0 error/chi2≈1，数据有效）。但取消节流确使大 |z| 充分收敛更慢（30 vs 12 迭代 × 大 PSF 模板渲染）。
**建议**：nominal MC 用 per-fit 看门狗 + 限 LM 迭代上界（够收敛即可，如 ≤20）+ 必要时缩 window；或大 |z| 用更省的渲染。

---

## 4. LOW / DOC

### E9 [DOC, FIXED] 文档漂移
README 旧分支名/「下一步 Task 3」、docs/archive/HANDOFF §10.4 commit 列表停在 Task 3 —— 已在清理 commit 修正并登记 5D 文件。

### E10 [HIGH, RETIRED(§6 清理已落地)] Task 5 机器过度生长且建立在错误基底
> **已解决**：过度生长的 coverage/κ/LUT/acceptance 机器(6 源+5 测试+task5_diagnose)已删除，替换为单一 `validate_nominal_deliverable`(真实链路)。`lookup_template_uncertainty_lut` 保留(接交付物模板路径，Task 6 改存 σ_model)。下方为历史记录。
**现象**：Task 5 衍生出 `compute_mc_coverage`(κ) / `write_template_uncertainty_lut` / `classify_nominal_acceptance` / `apply_lut_calibration_to_records` / `compute_theta_slope_acceptance`(重实现交付物斜率)，多数**与交付物链路脱节**且以 E2 的同义反复 κ 为基。
**根因**：增量打补丁，未回到「nominal 该验证交付物 U(θ)」的第一性问题。
**建议**：按 §6 修正框架，**精简**为「跑真实链路 + 验无偏 + 验 θ 层 coverage」，让 LUT/κ/classify 这套要么接回真实链路要么退役。

### E11 [LOW, OPEN] 仿真器与模板的放大率 M 处理不一致（被 |M|=1 掩盖）
**现象**（逐行核查渲染发现）：
- 模板 `render_ideal_pattern_mask`：`du_um = du_pix · p / |M|`（**除 M**，把 image 像素正确映回 object μm，再比 object 半径 `R_um`）。
- 仿真器 `render_concentric_circles`/`render_crosshair`：`r_um = canvas_dist · sim_sub_pix_um`（`sim_sub_pix_um=p/oversample` 是 **image-plane** 子像素，**不除 M**），却直接比 object 半径 `R_um`。
**判定**：物理上 `r_image_um = |M|·r_object_um`，暗区应判 `r_image < |M|·R_object`。模板做对了，仿真器漏了 `×|M|`。**|M|=1（本项目，M=−1）时两者一致、无影响**；**|M|≠1 时仿真器会按错误尺度渲染、且与模板失配。**
**建议**：仿真器渲染统一除 M（或显式注明"radii 已是 image-plane"），加 `|M|≠1` 的单测守护。

### E12 [LOW, OPEN] 全代码审计补充的轻微项（运维/文档/脚手架，不影响交付物正确性）
逐文件审计新发现，均属轻微，记此备查：
1. `write_template_uncertainty_lut.m:78` `sigma_model_default=0.05` 硬编码兜底（魔法数，违反"阈值走 cfg"），仅在 `mc_summary` 缺 `cfg_snapshot.template_default_sigma_model_pix` 时触发；属 E10 待退役/改造的 LUT 机器。
2. `get_mc_preset.m:6` 文件头注释 "small … 1,500 fits" 过期（实际 4,500；正文规模对照表已是 4,500）。
3. `run_pair_crosstalk`：isolated 与 paired 用**不同 noise 种子**（`seed+k*7919` vs `+1`），`bias_pix` 因此含 √2·σ_centroid 噪声底，非纯串扰；用同种子可在差分里抵消噪声、隔离纯串扰。属表征 demo，不在交付物判定链路。
4. `write_chinese_report.m:485` 图示文本写 `斜率 k_x×(p_um_per_pix/M)`，应为 `/|M|`（纯文档；|M|=1 且实际代码用正确 signed `sens`，数值无影响）。
5. `compute_theta_slope_acceptance` 死字段 `rms_mag_mrad`（见 E5 末；恒 NaN）。

---

## 5. 已修正但留痕的「弯路」（过程记录，非未决 bug）

| 弯路 | 错在哪 | 已被什么取代 |
|---|---|---|
| 单帧高斯 coverage∈[0.63,0.75] 硬门 | 离散 3-phase 人为三峰 + 卡单帧而非交付物 θ | 连续 phase (Step A) + θ 层验收 |
| σ_used 解析 N_frame 折算 (E3) | 池化散布当每帧噪声 | 多帧 MC 直接测量 |
| RMS|θ_fake|≤0.005/0.025 门 (E4) | 孤立阈值欠定 | （应）下沉交付物 U(θ) |
| κ_θ≤2 硬门 + 「均匀 σ_model」结论 (E5,E6) | 权重不一致 + 与偶对称矛盾 | （应）基于交付物 u(θ) 的 θ 层 coverage |

---

## 6. 修正框架要点（详见 PROJECT_SPEC §「nominal 验证的正确设计」）

> **✅ 已落地（清理 commit）**：旁路量机器全部退役，nominal 验收由 `reliability/mc/validate_nominal_deliverable.m`(消费真实 `per_zpoint`→`per_feature_round`) 实现，单测 `test_validate_nominal_deliverable`。下列 1–4 为设计要点（V1 无偏 / V2 κ_θ_real / V3 预算），现已是落地口径。

1. **nominal MC 跑真实交付物链路**：每个「测量」(一个亚像素位置/视场点 × N_frame 帧/z × N_round) → `per_zpoint`→`per_feature_round` → 得 `(θ̂_m, u(θ)_m)`。**不重实现**斜率/SE。
2. **三个非冗余判据**：
   - (V1) 无偏：`|mean_m θ̂_m| ≪ U_target`（Type-B 系统）。
   - (V2) U(θ) 诚实（θ 层 coverage）：`κ_θ = std_m(θ̂_m)/rms_m(u(θ)_m) ≈ 1` 或 1σ coverage≈68%。**用交付物自己的 u(θ)**，非同义反复、权重一致。
   - (V3) 适用性（预算）：典型/分位 `U(θ)_m(k=2, 含全项) ≤ U_target`。绝对预算判定在此/Task 7，不在孤立 RMS 门。
3. **σ_model 的正确归类**：跨单元（相位/视场）的系统性是 **Type-B (σ_model)**，应在预算里作系统项，**不应**靠 κ 把它塞进 per-frame 随机 σ（E1/E2 的混淆）。Task 6 stress 量化 σ_model。
4. **统计严谨性**：所有「散布」给抽样误差（30 phase → RMS ±13%）；区分 Type A(随机) / Type B(系统)；区分 within-measurement / cross-measurement 两层方差。

---

## 7. 核心拟合算法核查结论（已逐行验证 — 数学正确）

> 对"核心拟合算法"做了逐行核查，结论：**前向模型、拟合、Jacobian、协方差数学正确。**
> 之前自称"已完整审查"不准确（当时只读了入口/集成层），此节为补做的真核查。

| 模块 | 核查点 | 结论 |
|---|---|---|
| `solve_linear_nuisance_qr` | `α=R\(Q'b)` 解 LS, A=QR economy, 禁 inv | ✓ 正确 |
| `template_objective_center_only` | 模型 `I=b0+bu·Δu+bv·Δv−a·T`, varpro, 残差 `A·α−I` | ✓ 正确 |
| `template_jacobian_center_analytic` | 平移不变 `∂T/∂u_c=−∂T/∂u_pix`, 中心差分+复制边界 | ✓ 推导正确 |
| `template_center_covariance` | `J_θ=[−bu−a∂T/∂u_c, …]`(**含背景重定心 −bu, 常被漏, 此处对**); Schur `Σ_θ=σ̂²(J_θ⊥'J_θ⊥)⁻¹`, `σ̂²=‖r‖²/(n−6)`, 全 backslash | ✓ 标准 profile-likelihood 协方差, 正确 |
| `render_ideal_pattern_mask` vs `render_concentric_circles`/`render_crosshair` | 暗区几何 | ✓ 一致 |
| `simulate_feature_patch` truth 注入 | `u_c_canvas=(u_true−0.5)·S+0.5` ↔ 输出像素 u_true 中心 | ✓ 精确, 特征确在声称的 u_true |
| `apply_PSF`(仿真) vs `build_psf_kernel_gaussian`+`apply_psf_to_template`(模板) | 有效像素 PSF σ | ✓ 都=σ_pix (仿真多一个 box-downsample, 属有意失配) |
| `ncc_initial_center` | 符号对齐 + normxcorr2 + 抛物线亚像素 (仅初值) | ✓ 功能性正确 (LM 精化) |
| `compute_sigma_used` | `max(κσ_fit,σ_mc_floor,σ_model,σ_floor)` 保守; NaN/Inf 传递 | ✓ 公式正确 |
| `per_zpoint` | 四类 σ (repeat 帧散布/√N_eff + fit 协方差/√N_eff + max) + AR(1) N_eff | ✓ 正确 |
| `per_feature_round.wls_qr_fit` | QR 禁 inv + `cov=R\(R'\I)·max(1,chi2_red)` 外缩放 | ✓ 正确 |
| `compute_uncertainty_raw` | `u²=sens²u_k²+u_stage²+u_rep²` RSS + 矢量合成 + k=2 | ✓ 正确 |
| `global_synth`+`combine_object_image_verdict` | worst-feature θ + 其 U; `θ̂+U_k2≤θ_spec` (ISO 14253-1 护带) | ✓ 正确 |

> **总结论**：**交付物「测量→θ̂±U→判定」整条链路数学正确、计量稳健。** 所有未决问题
> (E1–E5/E10) **局限在 Task 5 的 nominal-MC 标定脚手架**(校准了脱节/同义反复的旁路量),
> **不影响交付物测量本身的正确性**。修正 = 让标定接回这条已验证的真实链路 (§6 / PROJECT_SPEC §5)。

**计量注记（非 bug，标准局限）**：
1. 协方差 `σ̂²·G⁻¹` 假设残差 i.i.d. 白噪声；模型失配残差有色 → σ_fit 在有失配时偏**保守**（安全方向）。
2. 像素锁定 (pixel-locking)：干净亚像素点精度 0.0001–0.002 pix（phase=0.5），偏离点（phase=0.25/0.75）单帧 bias 可达 ~0.015 pix。**但因 PSF 偶对称（E6），该 bias 偶于 z → 对 θ 斜率贡献≈0**（实测 mean θ_fake≈0.002 印证）。故不损 θ 无偏性。

**待核项已清零**：上一版 §7 末列的 legacy `fit_concentric_center`/`fit_crosshair_center`/`extract_radial_edges`、`global_synth`/`combine_object_image_verdict`、`template_jacobian_center_fd` 均已在后续逐行核查中确认正确（见 §8 全代码审计）。

---

## 8. 全代码审计完成（本轮 — "细致检查全部代码"）

> **路径说明(2026-06 重组后)**:本节是审计当时(重组前)的快照,所列 `src/fit/`·`src/integration/`·`src/mc/` 等为**旧路径**,且含已删除文件(fit_A2_center / compute_mc_coverage 等)。新结构见 [README](./README.md) / [ARCHITECTURE §8](./ARCHITECTURE.md)(原 CONTEXT §10 归档于 docs/archive/)。保留本节作审计记录。

> 应"一定要全面深刻检查…我给你充分的时间，要细致检查全部代码"，对仓库**全部计算与分析源码逐文件逐行**核查完毕。下列模块均已读并验证数学/逻辑正确性。

**拟合核 `src/fit/`（25 文件，全部正确）**：核算子 `solve_linear_nuisance_qr`/`template_objective_center_only`/`template_jacobian_center_analytic`/`_fd`/`template_center_covariance` + 主入口 `fit_template_center`（外层仅 (u_c,v_c) varpro，内层 QR 投影 nuisance；内置 LM = Marquardt 阻尼 `H=JtJ+λdiag(JtJ)`、backslash 解、λ/3 收 ÷ λ×5 放，禁 inv）+ 薄壳 `_A`/`_B`/`fit_A2_center` + Tier-2 `fit_R7_only`(scale 固定 dof=N−2、QR 协方差)/`extract_R7_edges_relaxed`(E7 符号、DoG 匹配滤波) + 模板基建 `render_template_patch`/`render_ideal_pattern_mask`(aa=4)/`build_psf_kernel_gaussian`(归一高斯)/`apply_psf_to_template`(conv2)/`ncc_initial_center`(normxcorr2 坐标映射正确) + legacy `fit_concentric_center`/`fit_crosshair_center`/`extract_radial_edges`/`extract_1d_edges`/`huber_irls`/`fit_background_plane` + `compute_sigma_used` + `fit_feature_center`/`lookup_template_uncertainty_lut`。

**仿真侧 `src/simulation/`（12 文件，全部正确）**：`simulate_feature_patch`/`render_feature_canvas`/`render_concentric_circles`/`render_crosshair`/`apply_PSF`/`compute_psf_sigma`(偶对称)/`add_background_and_noise`(`I=I_norm·B` 亮度调制 + 同方差高斯 + 12bit 量化；与模板"1=暗"反号但 fit 振幅 a>0 吸收，自洽)/`build_feature_spec`/`build_grid_layout`/`fourier_shift2`(备用)/薄壳 `simulate_A2_patch`/`render_A2_analytical`。模板(aa=4)与仿真(oversample=10)**有意失配**避免 inverse crime（探针1 已取证）。

**集成侧 `src/integration/`（19 文件，全部正确）**：交付链 `per_zpoint`/`per_feature_round`/`compute_uncertainty_raw`/`global_synth`/`combine_object_image_verdict` + 驱动 `run_pattern_telecentricity`/`run_pair_crosstalk` + 接线/别名 `attach_template_shadow_fit`/`add_fit_alias_fields`/`add_algorithm_qc_alias_fields`/`attach_truth_snapshot`/`compute_stage_runout_truth`/`fit_truth_slope_equal_weight`/`compute_feature_window_pix`/`get_default_field_grid` + 校验 `validate_cfg`/`validate_pipeline_config` + 报告 `write_summary_json`/`write_chinese_report`。

**MC 标定侧 `src/mc/`（11 文件）**：`get_mc_preset`/`build_mc_jobs`(**✓ phase 跨 z 恒定 → 零斜率验收前提成立**)/`make_mc_record_template`/`run_single_mc_fit`(truth=N/2+phase 与 z 无关 → 零 θ 注入)/`run_nominal_mc_matrix`/`compute_mc_coverage`/`compute_mc_coverage_split_by_phase`/`classify_nominal_acceptance`/`apply_lut_calibration_to_records`/`write_template_uncertainty_lut`/`compute_theta_slope_acceptance`。**各函数内部数学自洽**；未决问题在**语义/框架层**(E1/E2/E5/E10)，非函数实现错误。

**配置/驱动/独立模块**：`cfg_default`（物理常量逐一核对：M=−1、p=2.5、NA=0.068、λ=0.625；A1:A2:A3:A4 半径严格 2:1:0.5:0.25 且单调；z 对称含 0；PSF 系数 0.5=均匀盘单轴 σ=R/2；spec 0.20mrad、U_k2 0.05mrad）；`reliability/run_nominal_validation`(σ_model=σ_mc_floor=0 nominal 视角正确)/`task5_diagnose`；`simulation_uncertainty_test`(`compute_statistics` `N_required=⌈(s/crit)²⌉`、`simulate_frame_set`)。

**守护/探针**：`test_no_inv_usage`(剥注释/字符串后 regexp，正确)、`probe_inverse_crime`(干净 inverse-crime)、`test_theta_slope_acceptance`(T1 因 z-无关 σ 无法暴露 E5，见 E5)。

**未逐行（纯展示/IO，不影响科学性）**：`viz/`(13 绘图)、`demos/`(11)、`simulation_uncertainty_test/viz/` 及 `config_test`/`generate_report`/`save_results`/`run_uncertainty_test`、其余 `tests/`(已抽查关键守护用例)。

**最终结论（不变且加强）**：**交付物「单帧 fit → per_zpoint → per_feature_round → U(θ) → verdict」整条链路数学正确、计量稳健**——核拟合 / 协方差 / WLS / 合成 / ISO 14253-1 判定均无误，物理常量正确，仿真 truth 注入精确，模板/仿真有意失配。**所有未决问题 (E1/E2/E5/E10/E11/E12) 严格局限于 Task 5 nominal-MC 标定脚手架的统计框架层**（校准旁路量 / 同义反复 / 权重不一致 / 过度生长 / |M|=1 掩盖 / 文档运维），**不触及交付物测量本身**。修正方向不变：按 §6 让 nominal 标定接回这条已验证的真实链路。
