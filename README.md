# LS 双远心镜筒远心度测试 — 仿真与拟合工具集

> 测一个 LS 双远心镜筒的远心度是否 ≤ **0.20 mrad**. 仿真 + 反算工具集.
> 9 种 pattern (A1-A4 同心圆 / B1-B5 十字线), MATLAB R2020a+ / Octave 6+.

> **⚠️ 结构已重组 (2026-06)**:代码按 `solve/`(可独立打包的解算核心)、`simulate/`、`reliability/` 三层重新收纳,
> 并删除了并行旧模块 (`simulation_uncertainty_test/`) 与 A2 旧脚手架。解算核心的权威说明见 **[solve/README.md](./solve/README.md)**。
> 文档已整合(2026-06):根目录 7 个说明文档各司其职;历史/已完成文档(CONTEXT/HANDOFF/TASK5/TASK6/claude-handoff)归档于 [docs/archive/](./docs/archive/)。ERROR_LOG §8 全代码审计快照含重组前旧路径(已标注),作审计记录。

---

## 文档导航

| 文档 | 用途 |
|---|---|
| **[PROJECT_FINAL_REPORT.md](./PROJECT_FINAL_REPORT.md)** | **★ 完整项目总结报告(面向小白/汇报/评审:背景→原理→技术路线→探索过程→指标→经验→后续,术语全解释,图文并茂)** |
| **[SUMMARY_REPORT.md](./SUMMARY_REPORT.md)** | **一页执行摘要(图文并茂,快速概览)** |
| **[PROJECT_SPEC.md](./PROJECT_SPEC.md)** | **项目说明: 背景/目的/算法/不确定度链路/nominal 验证正确设计/实测如何测 (计量严谨口径, 必读)** |
| **[ERROR_LOG.md](./ERROR_LOG.md)** | **审计/错误日志: 框架与统计缺陷、弯路、根因、修正方向** |
| **[ARCHITECTURE.md](./ARCHITECTURE.md)** | **架构 · 工作流图解(Mermaid/PNG)· 开发参考(数据契约/硬规则/流程)** |
| **[HOW_TO_USE.md](./HOW_TO_USE.md)** | 操作 demo 手册 (跑端到端 / 改参数 / 看图) |
| **[results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md)** | **仿真表征结果汇总 (能力总表 / θ-恢复 / 图, 必读)** |
| **[IMPROVEMENT_PLAN.md](./IMPROVEMENT_PLAN.md)** | **改进计划 (下一步 + σ_model/runout 预算, 原 TASK6 已并入)** |
| [docs/archive/](./docs/archive/) | 历史存档: CONTEXT / HANDOFF(Task 路线图) / TASK5 复盘 / TASK6 σ_model 详档 / claude-handoff |

---

## 30 秒上手

MATLAB R2020a+, `cd` 到项目根目录:

```matlab
code_test()              % 核心 19 项回归 (< 5 分钟; 全量见 run_all_tests)
run_end_to_end_demo()    % 注入 θ_x=0.10 mrad, 跑 A2 全流程, ~ 2 分钟
```

跑完看 `output/e2e_demo/<时间戳>/per_pattern_A2/report_ch.md` — 中文报告含每 z 点拟合详情 / 图表说明 / 不确定度预算 / 未实现字段清单。

---

## 一句话状态

**Task 0–7 全部落地;nominal 验证三层全过**，legacy 行为零破坏。
经全代码审计 + Monte-Carlo + 真实交付物链路验证确认：
- **测量链路数学正确**（逐行审计，ERROR_LOG §7/§8）、**算法无偏**（PSF 偶对称 → θ 斜率无系统项，E6/E13）、**交付物 U(θ) 诚实保守**（真实 `per_zpoint`→`per_feature_round` per-phase：`κ_θ_real=0.25–0.68 <1`，§6）。
- 早期"首版 FAIL / κ_θ=21"已定性为 **Task-5 标定脚手架的旁路量假象**（per-frame coverage κ / umu-κ_θ 测的是 θ-无关的相位相关偶 bias = pixel-locking）。该脚手架**已退役删除**，nominal 验收改由 `validate_nominal_deliverable`(真实链路) 实现。
- **pixel-locking 偶 bias 小**（~0.006 pix）且被交付物 √chi2 缩放正确覆盖；**A4(最小特征)弃用**（本征噪声大、最 marginal）。
**Task 6**（σ_model）:本测量装置下 θ σ_model ≈ 0（对称靶标/纯轴向 Z/远心洁净台,见 [IMPROVEMENT_PLAN §σ_model](./IMPROVEMENT_PLAN.md)）。**Task 7**（pattern×z acceptance gate + zero-slope sweep + 报告口径）已落地,默认 off → bit-exact。**七个 Task 全部完成**;审计/清理见 **[ERROR_LOG.md](./ERROR_LOG.md)**。

> **关于 "Task 1–7"**: 是**历史开发阶段编号**, 已全部完成并固化为当前 `solve/simulate/reliability` 结构。新工作按**功能命名**(如 `run_precision_scan`/`run_nominal_validation`), 不再新增 "Task N"; 任务史见 [docs/archive/HANDOFF.md](./docs/archive/HANDOFF.md)。

> **⚠️ 测量有效性(2026-06-04,订正)**:nominal 验证只在 **θ=0** 下确立 U 诚实/无偏;**非零远心度恢复**的结论是 —— **只有 legacy(A1/A2)能测**:A2 注入 0.20→反算 0.205,线性无偏。**模板法(A3/A4/B5)被 pixel-locking 压成 ≈0**(注入 0.20→反算 0.008,bias≈−θ)→ 系统性低估,**不可用于测量(漏检风险)**。机理坐实:增益随位移升向 1(0.12px→0.70,1.2px→0.93),小亚像素位移被锁向整数栅格。
> (注:6-03 中途曾把此结论误当成 suite 异常而**撤回**,改写成"模板可测 0.182";该 0.182 从未复现,**那次撤回本身是错的,现已恢复正确结论**。详见 [results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md) 的"订正历史"。)
> **关于候选修复**:`cfg.template_seed_from_legacy`(coarse→fine 初值播种)是**已实现的候选修复**,隔离验证有效;但**全链路 θ-恢复仅一次单 seed(0.182,待复核),尚未替代 legacy 放行路径,A3 当前仍不放行**。详见 SIMULATION_RESULTS §2.4。

---

## 仓库结构 (概览)

```
test/
├── solve/            ★ 解算核心 (可独立打包; 不依赖 simulate/reliability; 见 solve/README.md)
│   ├── config/          cfg_default + 校验
│   ├── geometry/        靶标几何 + PSF + ROI 窗口
│   ├── single_frame/    单帧质心拟合 (legacy 边缘法 + PSF-aware 模板法)
│   ├── per_z/           per_zpoint (单 Z 聚合)
│   ├── telecentricity/  per_feature_round (WLS) + 不确定度合成 + 护带判定
│   ├── viz/  utils/
├── simulate/         仿真 (依赖 solve/)
│   ├── core/            simulate_feature_patch + render + PSF + 噪声 + 量化
│   ├── drivers/         run_pattern_telecentricity 等流水线驱动
│   ├── glue/            truth / alias / shadow 估计器切换 (仅仿真验证用)
│   ├── report/          summary.json + 中文报告    viz/  octave_compat/
├── reliability/      可信度 (依赖 solve/ + simulate/)
│   ├── mc/              nominal MC + validate_nominal_deliverable + σ_model 探针
│   ├── probes/          诊断探针    reliability/run_nominal_validation.m
├── tests/            单元/集成/回归 (跑 run_all_tests)
├── demos/            可运行 demo (run_end_to_end_demo 等)
├── code_test.m / run_all_tests.m
├── *.md              7 个说明文档 (SUMMARY_REPORT / PROJECT_SPEC / ARCHITECTURE / HOW_TO_USE / IMPROVEMENT_PLAN / ERROR_LOG)
└── docs/archive/     历史存档 (CONTEXT / HANDOFF / TASK5 / TASK6 / claude-handoff)
```

依赖方向:**`solve/` 在最底层、不向外依赖**(已用依赖闭包校验,故可整体打包);`simulate/` 依赖 `solve/`;`reliability/` 依赖二者。

---

## 关键命令

```matlab
% 测试
code_test()              % 核心 19 项回归, < 5 分钟
run_all_tests()          % 全量, < 10 分钟
test_no_inv_usage()      % 静态检查: 禁 inv()

% 端到端
run_end_to_end_demo()                                  % 默认 A2
run_end_to_end_demo('output', struct('pattern_list', ...
    {{'A1','A2','A3','A4','B1','B2','B3','B4','B5'}}))  % 9 patterns

% 单 pattern smoke
res = run_pattern_telecentricity('B3', field_uv, truth, cfg, opts);
```

更多见 [HOW_TO_USE.md](./HOW_TO_USE.md).

---

## 当前开发分支

```
claude/admiring-cerf-O6n4N
```

Task 0–7 全部落地;**nominal 三层验证通过、旁路量脚手架退役;Task 6 σ_model≈0(本装置);Task 7 acceptance gate + zero-slope sweep 默认 off→bit-exact**。代码已重组为 solve/simulate/reliability 三层(见 solve/README.md)。

---

## 硬性规则 (开发前必看)

完整列表见 [ARCHITECTURE.md §9](./ARCHITECTURE.md), 最容易踩坑的几条:

1. **禁 `inv()`** (硬性规则, `test_no_inv_usage` 守护)
2. 所有变量名带单位后缀 (`_pix` / `_um` / `_mm` / `_mrad` / `_DN`)
3. 阈值全部走 `cfg`, 函数体内禁魔法数
4. 默认 `cfg.estimator_mode='legacy'` 不能破坏现有数值结果
5. 新增字段走 alias-only, 不重命名旧字段 (见 ARCHITECTURE.md §9)
6. struct array 字段集一致 (任何 fit 分支返回同一字段集, 见 ARCHITECTURE.md §7/§9)
7. 测试用 `assert`, 不允许"目视检查"

---

## 联系

具体问题查文档 (PROJECT_SPEC / ARCHITECTURE / HOW_TO_USE) 或代码注释.
开发流程见 [ARCHITECTURE.md §10](./ARCHITECTURE.md);AI 协作模板见 [docs/archive/HANDOFF.md §11](./docs/archive/HANDOFF.md).
