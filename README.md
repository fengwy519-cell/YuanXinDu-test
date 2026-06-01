# LS 双远心镜筒远心度测试 — 仿真与拟合工具集

> 测一个 LS 双远心镜筒的远心度是否 ≤ **0.20 mrad**. 仿真 + 反算工具集.
> 9 种 pattern (A1-A4 同心圆 / B1-B5 十字线), MATLAB R2020a+ / Octave 6+.

---

## 文档导航

| 文档 | 用途 |
|---|---|
| **[PROJECT_SPEC.md](./PROJECT_SPEC.md)** | **项目说明: 背景/目的/算法/不确定度链路/nominal 验证正确设计/实测如何测 (计量严谨口径, 必读)** |
| **[ERROR_LOG.md](./ERROR_LOG.md)** | **审计/错误日志: 框架与统计缺陷、弯路、根因、修正方向** |
| **[ARCHITECTURE_AND_DEV.md](./ARCHITECTURE_AND_DEV.md)** | **代码结构 / 数据结构契约 / 开发硬规则 / 步骤 / 审计后重构方向** |
| **[CONTEXT.md](./CONTEXT.md)** | 项目背景, 硬件, 算法路径, **架构原则 (历史)** |
| **[HANDOFF.md](./HANDOFF.md)** | 当前进度 + **Task 3-7 路线图 (接手用)** |
| [TASK5_DIAGNOSIS_AND_PLAN.md](./TASK5_DIAGNOSIS_AND_PLAN.md) | （历史存档）Task 5 复盘弯路；结论已并入 ERROR_LOG，旁路量机器已退役 |
| **[HOW_TO_USE.md](./HOW_TO_USE.md)** | 操作 demo 手册 (跑端到端 / 改参数 / 看图) |

---

## 30 秒上手

MATLAB R2020a+, `cd` 到项目根目录:

```matlab
code_test()              % 跑 Task 0-5C 相关 ~20 个测试 + 关键回归, < 5 分钟
run_end_to_end_demo()    % 注入 θ_x=0.10 mrad, 跑 A2 全流程, ~ 2 分钟
```

跑完看 `output/e2e_demo/<时间戳>/per_pattern_A2/report_ch.md` — 中文报告含每 z 点拟合详情 / 图表说明 / 不确定度预算 / 未实现字段清单。

---

## 一句话状态

**Task 0-4 全部落地；nominal 验证完整收尾（三层全过）**，legacy 行为零破坏。
经全代码审计 + Monte-Carlo + 真实交付物链路验证确认：
- **测量链路数学正确**（逐行审计，ERROR_LOG §7/§8）、**算法无偏**（PSF 偶对称 → θ 斜率无系统项，E6/E13）、**交付物 U(θ) 诚实保守**（真实 `per_zpoint`→`per_feature_round` per-phase：`κ_θ_real=0.25–0.68 <1`，§6）。
- 早期"首版 FAIL / κ_θ=21"已定性为 **Task-5 标定脚手架的旁路量假象**（per-frame coverage κ / umu-κ_θ 测的是 θ-无关的相位相关偶 bias = pixel-locking）。该脚手架**已退役删除**，nominal 验收改由 `validate_nominal_deliverable`(真实链路) 实现。
- **pixel-locking 偶 bias 小**（~0.006 pix）且被交付物 √chi2 缩放正确覆盖；**A4(最小特征)弃用**（本征噪声大、最 marginal）。
**下一步：Task 6**（stress simulation 量真实 σ_model + 建 pattern-z acceptance 表，A4 判 Reject）→ **Task 7**（最终 k=2 预算）。审计/清理全程见 **[ERROR_LOG.md](./ERROR_LOG.md)**。

---

## 仓库结构 (概览)

```
test/
├── README.md / CONTEXT.md / HANDOFF.md / HOW_TO_USE.md
├── code_test.m                       一键跑本轮 Task 相关测试
├── cfg/cfg_default.m                 所有阈值的唯一来源
├── src/
│   ├── simulation/                   仿真侧 (PSF + 噪声 + 12-bit 量化)
│   ├── fit/                          拟合侧 (legacy + Task 2 模板基础设施)
│   ├── integration/                  集成侧 (per_zpoint / per_feature_round / WLS)
│   └── utils/
├── viz/                              出图
├── demos/                            可运行 demo
├── tests/                            单元 / 集成 / 端到端 (跑 run_all_tests)
├── simulation_uncertainty_test/      独立 (z, N) 扫描模块
└── octave_compat/                    Octave 后备 shim
```

完整文件清单见 [CONTEXT.md §10](./CONTEXT.md).

---

## 关键命令

```matlab
% 测试
code_test()              % ~20 个相关测试, < 5 分钟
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

Task 0 / 1 / 2 / 3 / 4A-4C 已落地；**nominal 验证(全代码审计 + MC + 真实链路 κ_θ_real)完整收尾，旁路量脚手架已清理退役**. 完整 commit 列表见 [HANDOFF.md](./HANDOFF.md). **下一步 Task 6 (stress σ_model)**.

---

## 硬性规则 (开发前必看)

完整列表见 [CONTEXT.md §8.6](./CONTEXT.md), 最容易踩坑的几条:

1. **禁 `inv()`** (硬性规则, `test_no_inv_usage` 守护)
2. 所有变量名带单位后缀 (`_pix` / `_um` / `_mm` / `_mrad` / `_DN`)
3. 阈值全部走 `cfg`, 函数体内禁魔法数
4. 默认 `cfg.estimator_mode='legacy'` 不能破坏现有数值结果
5. 新增字段走 alias-only, 不重命名旧字段 (见 CONTEXT.md §8.2)
6. struct array 字段集一致 (任何 fit 分支返回同一字段集, 见 CONTEXT.md §8.4)
7. 测试用 `assert`, 不允许"目视检查"

---

## 联系

具体问题查文档 (CONTEXT / HANDOFF / HOW_TO_USE) 或代码注释.
开发流程 / AI 协作模板见 [HANDOFF.md §11](./HANDOFF.md).
