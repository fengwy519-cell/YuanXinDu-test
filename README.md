# LS 双远心镜筒远心度测试 — 仿真与拟合工具集

> 测一个 LS 双远心镜筒的远心度是否 ≤ **0.20 mrad**. 仿真 + 反算工具集.
> 9 种 pattern (A1-A4 同心圆 / B1-B5 十字线), MATLAB R2020a+ / Octave 6+.

---

## 文档导航

| 文档 | 用途 |
|---|---|
| **[CONTEXT.md](./CONTEXT.md)** | 项目背景, 硬件, 算法路径, **架构原则 (开发必读)** |
| **[HANDOFF.md](./HANDOFF.md)** | 当前进度 + **Task 3-7 路线图 (接手用)** |
| **[HOW_TO_USE.md](./HOW_TO_USE.md)** | 操作 demo 手册 (跑端到端 / 改参数 / 看图) |

---

## 30 秒上手

MATLAB R2020a+, `cd` 到项目根目录:

```matlab
code_test()              % 跑 Task 0-2 相关 11 个测试 + 关键回归, < 3 分钟
run_end_to_end_demo()    % 注入 θ_x=0.10 mrad, 跑 A2 全流程, ~ 2 分钟
```

跑完看 `output/e2e_demo/<时间戳>/per_pattern_A2/report_ch.md` — 中文报告含每 z 点拟合详情 / 图表说明 / 不确定度预算 / 未实现字段清单。

---

## 一句话状态

**Task 0-2 已落地**, legacy 行为零破坏, 模板渲染 + NCC 基础设施就位但**未接入主拟合**.
下一步是 **Task 3** (template centroid fit, shadow mode 接入). 详见 [HANDOFF.md](./HANDOFF.md).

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
code_test()              % 11 个相关测试, < 3 分钟
run_all_tests()          % 30 个全量, < 10 分钟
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
claude/admiring-fermi-b0oon
```

11 个 commit, Task 0 / 1A / 1B / 1C / 1D / 2 已完成 + 各类 fix. commit 列表见 [HANDOFF.md §10.4](./HANDOFF.md).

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
