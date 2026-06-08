# 远心度测量工具集 — 汇总报告

> **范围**:LS 双远心镜筒远心度 θ 的**仿真 + 反算**工具集(MATLAB R2020a+ / Octave 6+)。
> **状态**:打包收口(2026-06)。分支 `claude/template-subpixel-antilock`,`code_test` 19/19 绿。
> 配套权威文档:[ARCHITECTURE.md](./ARCHITECTURE.md) · [results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md) · [IMPROVEMENT_PLAN.md](./IMPROVEMENT_PLAN.md)

---

## 摘要(一页结论)

本工具集在**仿真层面**验证了远心度测量算法的**数学正确性**与**不确定度(U)链路的诚实性**。核心结论:

- **legacy 边缘法(A1/A2)经全面验证可测远心度**:注入 θ=0.20 mrad → 反算 0.205(gain≈1、无偏),**U=0.025 mrad < 目标 0.05(k=2)**;4500-fit Monte-Carlo 证 θ=0 处 U 诚实(κ_θ≤0.73<1)。
- **PSF 模板法的"测不出非零 θ"被定位为优化器初值问题(H2),并提出候选修复(尚未放行)**:历史全链路 A3 在 θ=0.20 时被 pixel-locking 压成 **≈0(0.008)**(漏检风险);coarse→fine 候选修复隔离验证有效,但**全链路 θ-恢复仅一次单 seed(0.182,gain≈0.85,待复核),不构成达标依据。A3 当前不作为放行测量路径。**
- **代码**:`solve`(可独立打包)/ `simulate` / `reliability` 三层;19 项回归全绿;语言纯洁度(纯 MATLAB,无 Octave-id/裸 printf)已审。
- **边界**:仿真完成的是"**算法对不对**";"**实测达不达标**"取决于系统误差(台 runout、像差),这部分仿真只搭了脚手架——见 §7。

![算法框架](results/figs/arch_algo.png)
<sub>**图 0 算法框架**:远心度 θ 使像点质心随离焦 z 线性平移;扫 z、逐 z 测质心、WLS 拟合斜率 k → θ̂=sens·k,再按 ISO 14253 护带判定。</sub>

---

## 1. 项目与硬件

| 项 | 值 |
|---|---|
| 规格 | θ ≤ **0.20 mrad**;扩展不确定度 U ≤ **0.05 mrad(k=2)** |
| 光学 | M=−1,p=2.5 µm/pix,NA=0.068,λ=0.625 µm,12-bit |
| 灵敏度 | sens = p/M = **−2.5 µm/pix**(θ̂ = sens·斜率) |
| 靶标 | 9 种 pattern:A1–A4 同心圆 / B1–B5 十字线 |
| 扫描 | 离焦 z = ±1.5 mm(7 点)· 每 z 10 帧 · 噪声 20 DN · object 侧 |

**原理**:远心镜筒主光线残余倾角 θ → 离焦时质心横移 Δc = M·θ·z / p。扫 z 拟合斜率即得 θ;偶对称扫描使相位相关偶 bias 在斜率中抵消。

---

## 2. 代码架构(三层)

![三层架构](results/figs/arch_layers.png)
<sub>**图 1 三层架构**:`solve/`(解算核心,不向外依赖、可独立打包)← `simulate/`(仿真)← `reliability/`(可信度)。硬规则:禁 inv()、单位后缀、cfg 阈值、legacy bit-exact。</sub>

![端到端工作流](results/figs/arch_workflow.png)
<sub>**图 2 端到端工作流**:`simulate_feature_patch`(超采样渲染→PSF→下采样→噪声/量化)→ `fit_feature_center`(legacy/模板分支)→ `per_zpoint`(单 z 聚合)→ `per_feature_round`(WLS 斜率→θ̂)→ U 合成 → 护带判定;`reliability` 对比已知 truth 做可信度闭环。</sub>

---

## 3. 核心结果

### 3.1 能力总表

![能力总表](results/figs/fig7.png)
<sub>**图 3**:±1.5mm / 10 帧 / 20DN,U 目标 0.05 mrad。绿=已验证**可放行**,红=不可放行。</sub>

| Pattern | 估计器 | 非零 θ 恢复 | U@θ=0 | **是否可放行** |
|---|---|---|---|---|
| **A2** | legacy | 0.20→0.205,gain≈1 | **0.025** | ★ 已验证可放行(最佳) |
| **A1** | legacy | 0.20→0.208,gain≈1 | 0.034 | 已验证可放行 |
| **A3** | 模板 | **历史全链路 0.20→0.008(锁死)** | 0.033 | ✗ **不放行**(候选修复待全链路复核) |
| A4 / B5 | 模板 | 仍锁≈0(legacy 失败→无 seed) | 0.039/0.047 | ✗ 待 legacy-无关初值 |
| B3 | 模板 | — | 0.167 | ✗ U 超标 |
| B1/B2/B4 | — | 失败(qc=0) | — | ✗ 不可用 |

### 3.2 θ-恢复(准确度)+ pixel-locking 破案与候选修复 ★ 本轮重点

![θ恢复与pixel-locking](results/figs/fig8_theta恢复_legacy_vs_模板.png)
<sub>**图 4 左**:A2 legacy 线性无偏跟到规格点(可放行);A3 模板**全链路锁死≈0(红,不放行)**;橙色虚线是 coarse→fine **候选修复的一次单 seed 全链路(0.182,待复核·非放行)**。**右**:pixel-locking 指纹——增益随位移增大升向 1,规格点 0.20mrad 仅产生 0.12px 位移,深陷锁定区。</sub>

**机理(H2,非 H1)**:模板拟合的目标函数极小**就在真值处**(初值放真值 → 两 solver 都 gain≈1.00);失效只是优化器从**整数像素初值**没迈到亚像素真极小(lsqnonlin 一步即收;抗锯齿 aa 无效→排除渲染缺陷)。
**候选修复(coarse→fine,已实现,未放行)**:`template_primary` 下 legacy 拟合先跑且 gain≈1 → 把模板优化器**初值播种到 legacy 质心** + 跳 NCC + 手写 LM 精修。
**证据强度**:隔离验证 0.13→0.97(方向对);全链路仅**一次单 seed**(0.20→0.182,gain≈0.85),既非多 seed 稳定、又偏小 10–15% → **不构成达标依据;A3 不放行,待全链路复核闭环。**

### 3.3 不确定度(U)诚实性 — 4500-fit Monte-Carlo(θ=0)

![U诚实性](results/figs/fig4.png)
<sub>**图 5**:κ_θ_real = std(θ̂)/mean(U) ≤ 0.73 < 1 → θ=0 处 U 覆盖真实散布、诚实保守。良率 A3 100% / B3 80% / A4 47%。</sub>

### 3.4 噪声鲁棒性 与 精度收敛(均为 legacy A2,可测路径)

![噪声鲁棒性](results/figs/fig9_噪声鲁棒性.png)
<sub>**图 6**:A2 legacy ≥40DN 边缘检测崩(实测须控 SNR ≲30DN);模板抗噪到 80DN——但其 θ 偏置使抗噪优势在测量上意义有限。</sub>

![帧数收敛](results/figs/fig3.png)
<sub>**图 7**:σ_θ ∝ 1/√N(随机部分);A2 仅 **5 帧**即 U<0.05。注:更多帧只降随机 U,**降不了系统 bias**(如 A3 的 ~10% 尺度偏)。</sub>

---

## 4. 本轮工作纪要(破案过程)

| 阶段 | 结论 | commit |
|---|---|---|
| 撤销错误前提 | 模板其实**锁死≈0**(撤回上一版"模板可测 0.182"的错误撤回) | `61e97d5` |
| **判机理** | **H2**(优化器初值),非 H1;init=truth→gain≈1、lsqnonlin iter1、aa 无效 | `85b86b0` |
| **修复** | coarse→fine:播种 legacy 质心 + LM + 跳 NCC | `5ae4200` |
| 收尾修 | LM 极小处误判失败(`a1afd3c`)、秩亏警告刷屏、**我引入的 Octave-id 崩 MATLAB**(`612ddc3`) | |
| 可视化 | Mermaid 文档 + 3 张 PNG 架构图 | `88e6965` `2c980c8` |

> 过程中有过"模板能/不能测非零 θ"的来回——最终由**三源一致**(用户独立复跑、隔离机理实验、原始扫描)+ **判定性机理实验**(init=truth)钉死,详见 SIMULATION_RESULTS 的"订正历史"。

---

## 5. 结论

- ✅ **当前唯一可放行测量路径 = legacy(A1/A2)**:gain≈1、U=0.025/0.034 达标、U 诚实。**这是工具集的主交付。**
- 🔶 **模板法 pixel-locking 病因已查清(H2,优化器初值)**;coarse→fine **候选修复已实现 + 隔离验证有效,但全链路仅一次单 seed(0.182,待复核)→ A3 不放行**。A4/B5 因 legacy 失败、无好初值,仍锁。
- ✅ **代码健康**:三层架构、19 项回归全绿、语言纯洁、文档/图与结论自洽。
- ⚠️ **未做**:**A3 候选修复的全链路复核闭环**;A4/B5 的 legacy-无关初值;B 系列窄线宽;**系统误差 σ_model(runout/像差)**。

---

## 6. 仿真 → 实测 的桥(打包时的关键认识)

| 维度 | 实测能否复用仿真成果 |
|---|---|
| **算法正确性 / 无偏性** | ✅ 直接转移(纯逻辑,与噪声无关) |
| **估计器特性**(legacy gain≈1 / 模板 locking) | ✅ 转移(是估计器×亚像素结构的性质) |
| **U 的随机部分** | ✅ **数据驱动**:`σ_repeat=std(逐帧质心)/√N`,实测自测真实 σ → U 自动跟真实噪声走。**"噪声不一样"最不用担心** |
| **系统误差(odd-in-z 伪 θ)** | ⚠️ **仿真盲区**:台 runout(∝z 横移,头号威胁)、非对称 PSF/像差(各向同性高斯画不出)——这些决定实测能否达 0.05mrad |

**实测接入**:同一个 `solve/` 直接跑真实图(verdict 走 `report_mode='measurement'`);新活是**标定仿真看不见的系统源**(量 runout 并扣、查 odd-in-z 残差、暗场/平场测真实 σ、多轮 u_rep),把它们作为 σ_model 项代进现成的 U 预算。

---

## 7. 附录

**关键命令(MATLAB)**
```matlab
code_test()                                   % 19 项核心回归
run_end_to_end_demo()                         % A2 全流程 demo + 中文报告
% A2 legacy θ-恢复(无偏); A3 模板(候选修复,全链路复核用,闭环前不放行):
cfg=cfg_default(); cfg.estimator_mode='template_primary'; cfg.template_primary_patterns={'A3'};
run_precision_scan('theta', struct('pattern','A3','cfg',cfg,'theta_list',[0 .05 .1 .15 .2],'verbose',true));
python3 reliability/viz/report_figs.py        % 重生成结果图
python3 reliability/viz/arch_figs.py          % 重生成架构图
```

**文件索引**
- 解算核心:`solve/`(config/geometry/single_frame/per_z/telecentricity)
- 仿真:`simulate/`(core/drivers/glue/report)· 驱动 `run_pattern_telecentricity`
- 可信度:`reliability/`(mc/probes;`run_precision_scan`、`probe_template_pixel_locking`、`run_nominal_validation`)
- 修复点:`simulate/glue/attach_template_shadow_fit.m`(播种 legacy 质心)、`solve/single_frame/fit_template_center.m`(LM)、`solve/config/cfg_default.m`(`template_solver`/`template_seed_from_legacy`)
- 文档:本报告 · `ARCHITECTURE.md` · `PROJECT_SPEC.md` · `results/SIMULATION_RESULTS.md` · `IMPROVEMENT_PLAN.md` · `ERROR_LOG.md`(历史存档见 `docs/archive/`)

**代码健康**:`code_test` 19/19(MATLAB)· 禁 inv() 静态守护(`test_no_inv_usage`)· legacy 默认 bit-exact。
