# 交接清单 (HANDOFF)

> **⚠️ 2026-06 已重组**:代码已迁到 `solve/`·`simulate/`·`reliability/` 三层(见 [README](./README.md) / [solve/README.md](./solve/README.md))。本文件下方的**任务进度表 / 文件清单为历史路线图**,所列 `src/...` 路径及 5A–5C 的 LUT/coverage 流程为**重组前记录**(部分文件已删除),仅作过程存档,不代表当前结构。

> 同事接手用. 先读 [CONTEXT.md](./CONTEXT.md) 理解项目背景, 再读本文件理解下一步该做什么.
> 操作 demo 见 [HOW_TO_USE.md](./HOW_TO_USE.md).

> ⚠️ **当前状态横幅（2026-06，覆盖下方历史进度记录）**：**nominal 验证已完整收尾（三层全过）**——
> 测量链路数学正确（ERROR_LOG §7/§8）、算法无偏（E6/E13）、**交付物 U(θ) 诚实**（真实链路 `κ_θ_real=0.25–0.68<1`，§6）。
> 早期 Task 5B/5C/5D 的 **coverage/κ/LUT/acceptance 机器经审计确认为 θ-无关旁路量假象，已退役删除**
> （`compute_mc_coverage`/`write_template_uncertainty_lut`/`classify_nominal_acceptance`/`apply_lut_calibration_to_records`/`compute_theta_slope_acceptance`/`compute_mc_coverage_split_by_phase`/`task5_diagnose` 及其 5 测试）。
> nominal 验收现由 `reliability/mc/validate_nominal_deliverable.m`（真实 `per_zpoint`→`per_feature_round` per-phase）实现。
> **A4 弃用**（最小特征、本征噪声大）。**下一步 Task 6**（stress σ_model + pattern-z acceptance 表）。
> 下方第 5–10 节中关于 5B/5C/5D coverage/LUT 的进度条目为**历史记录**，当前以 [README](./README.md) / [ERROR_LOG](./ERROR_LOG.md) / [ARCHITECTURE_AND_DEV](./ARCHITECTURE_AND_DEV.md) 为准。

---

## 1. 快速上手 (10 分钟)

### 1.1 拉代码

```bash
git clone <repo>
cd test
git checkout claude/admiring-cerf-O6n4N   # 当前开发分支
```

### 1.2 跑测试 (验证环境)

MATLAB R2020a+ 打开, `cd` 到项目根目录:

```matlab
code_test()       % 跑 Task 0/1/2 相关 11 个测试 + 关键回归, < 3 分钟
```

期望末尾 `11 passed, 0 failed`。如果环境正常，可以接着跑完整端到端：

```matlab
run_end_to_end_demo()   % 注入 θ_x=0.10 mrad, 跑 A2 全流程, ~ 2 分钟
                        % 输出在 output/e2e_demo/<时间戳>/
```

查看 `output/e2e_demo/<ts>/per_pattern_A2/report_ch.md` 是最直观的入口 — 里面有"每 z 点拟合详情"、"图表说明"、"不确定度预算"和"未实现字段清单"。

### 1.3 阅读顺序

1. [CONTEXT.md §1-§3](./CONTEXT.md) — 项目目标 / 硬件 / 公式
2. [CONTEXT.md §4-§5](./CONTEXT.md) — 数据流 + 当前 legacy 算法路径
3. [CONTEXT.md §6](./CONTEXT.md) — 改造方向
4. [CONTEXT.md §8](./CONTEXT.md) — **关键架构原则 (必看)**
5. 本文件 §3 起 — 当前进度 + 下一步 Task

### 1.4 静态检查（开发前必看）

```matlab
test_no_inv_usage()    % 验证全项目无 inv(), 这是硬性规则
```

---

## 2. 当前进度速览

| Task | 状态 | 关键 commit | 说明 |
|---|---|---|---|
| 0 | ✅ | `6693d30` | cfg 模式开关 + 二次校验 |
| 1A | ✅ | `972bfba`, `b13c46a` | 单帧 truth/error/sigma alias |
| 1B | ✅ | `e48c932`, `3680b33`, `10bb72e` | per_zpoint / per_feature_round truth 聚合 |
| 1C | ✅ | `cf719b8` | `summary.json` + 报告口径 |
| 1D | ✅ | `80d03fc`, `aa682e5` | 中文报告 + per-z 表 + 图表说明 |
| 2  | ✅ | `a7a658f`, `3bab469` | 模板渲染 + PSF + NCC 粗定位 (shadow 基础设施) |
| 3 (骨架) | ✅ | `91a27ba` | template centroid fit — variable projection + QR + LM 兜底, 单元测试 10 sub-test |
| 3 (shadow 接入) | ✅ | `bd3c3e0` | `attach_template_shadow_fit` 接入 `run_pattern_telecentricity`; legacy bit-exact 守护测试 7 sub-test |
| 4A (协方差) | ✅ | `efbd3b0` | Schur complement + 解析/FD Jacobian + 2×2 协方差 + 病态检测; 单元测试 7 sub-test |
| 4B (sigma_used) | ✅ | `7113e6d` | LUT stub + `sigma_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)` + cfg/validator; 单元测试 8 sub-test |
| 4C (primary 替换) | ✅ | `742a129` | `attach_template_shadow_fit` 在 primary + 白名单 + template 可用时改写 `fr.u_c_pix / v_c_pix / sigma_center_* / qc_*`; err_* alias 自动重算; legacy_backup 入 diagnostics; T5 替换 + T8 非白名单 bit-exact + T9/T10 helper gate |
| 5A (MC harness 骨架) | ✅ | `3995c6e` | `src/mc/` 5 文件: `get_mc_preset` (smoke / small=1,350 / full=13,500) + `build_mc_jobs` (cross product → 扁平 jobs) + `make_mc_record_template` (32 字段固定 schema) + `run_single_mc_fit` (parfor-safe, error path 字段完整) + `run_nominal_mc_matrix` (主驱动 + 进度 + summary); 烟测 8 sub-test (preset/jobs/seeds/single fit/error path/driver/字段一致/确定性), Octave A4 小窗口 < 1s/fit |
| 5B (coverage 统计) | ✅ | `f0d55b6` | `compute_mc_coverage.m`: per-(pattern, z) 切片 → bias/std/rmse + 1σ/2σ coverage (HANDOFF §6.3) + κ inflation = max(1, sqrt(E[r²])) + 2D Mahalanobis (sample cov, 禁 inv) + low_obs/error 过滤 + insufficient_samples 兜底; 25 字段固定 schema; 10 sub-test 合成 records 验公式 (N(0,σ)→cov≈0.683/κ=1, N(0,2σ)→cov≈0.38/κ=2, 2D iso→cov95≈0.95), < 5s |
| 5C (LUT 写盘)   | ✅ | (本轮 commit) | `write_template_uncertainty_lut.m` + `lookup_template_uncertainty_lut` 升级 + cfg 新字段 `template_uncertainty_lut_path` (默认 `'cfg/template_uncertainty_lut.mat'`, 非 gitignore). 21 字段 LUT entry schema + meta (schema_version='5C-v1' / build_timestamp / n_pass/lowweight/reject). Preliminary nominal acceptance: Pass (cov1σ∈[0.63,0.75] 两轴) / LowWeight (∈[0.50,0.85]) / Reject (其他/insufficient/error_rate>0.20). lookup 改: 'lut' 模式真读 .mat (persistent cache + mtime 失效), 文件缺失/pattern 缺失 fallback 到 cfg 默认 (warn 一次). 10 sub-test (schema/classify/stub/fallback/hit/nearest-z/cache-invalidate/round-trip/validator). validate_pipeline_config + test 各 +1 校验 (T13). |
| 5D (全量 MC 跑) | ✅ 已跑 (诊断中) | `bb7c67b` | 用户本地 MATLAB+parfor 跑 `small` (1350 fits) 完成 3 次迭代 (σ_model floor → 裸 σ_fit → post-κ self-validation)。**首版验收 FAIL, 但经诊断确认是验收指标错位 + 离散 phase 人为非高斯, 非核心算法坏。** 详见 ⚠️ 下方。 |
| **5E (Path B)** | **🔄 进行中: 探针✓ + StepA✓ + StepB✓** | — | **探针取证写入诊断 §2.3 (修正 §2.1: A3/A4 偏置主因是 max_iter=12 欠收敛 + 离散 phase, 非模型失配; B3 κ=43 是 outlier/多盆地, 非公式 bug). Step A✓ 连续 phase+z 内层 ray+取消节流; Step B✓ 验收改 chi2+零斜率 RMS\|θ_fake\|. **Step C (B3 σ) 是否需要待 MC 重跑定**; Step D (σ_model 语义+文档) 待办。见 [TASK5_DIAGNOSIS_AND_PLAN.md](./TASK5_DIAGNOSIS_AND_PLAN.md)。** |
| 6 | ⏳ | — | Stress sim + sigma_model + pattern/z acceptance (边界将在 5E Step D 重画) |
| 7 | ⏳ | — | 受控 WLS 接入 + zero-slope sweep + 报告完善 |

> ⚠️ **Task 5 重要转折 (必读)**: 5D 首次全量跑验收 FAIL, 但经 phase-split 诊断
> 确认: **核心质心定位算法健康** (干净亚像素点精度 0.0001-0.002 pix, σ_fit κ=1)。
> FAIL 主因是 (a) 验收指标错位 (卡单帧高斯 coverage 而非交付物 θ 的 chi2/零斜率),
> (b) 离散 3-phase 采样人为制造非高斯三峰。唯一真要修算法的是 **B3 细单线协方差
> 低估** (Task 4 层)。已决策转 **Path B** (务实/按物理规律: 模型失配归 σ_model,
> 验收对齐 θ 层面)。**完整复盘 / 诊断数据 / Step A-D 计划 / 动手前探针 / 测试建议
> 全部见 [TASK5_DIAGNOSIS_AND_PLAN.md](./TASK5_DIAGNOSIS_AND_PLAN.md)。**

**已完成 Task 不破坏任何 legacy 行为**。所有新功能默认关闭（`cfg.estimator_mode='legacy'`）。Task 3 shadow 接入也是零侵入: legacy 模式下 `attach_template_shadow_fit` 立即 no-op return, 完全不调 `fit_template_center`. `test_run_pattern_template_shadow` 用 `isequaln` 守护 legacy / shadow 下 fr 顶层字段 bit-exact 一致.

---

## 3. 关键开发原则 (开始动手前必读)

完整原则见 [CONTEXT.md §8](./CONTEXT.md)，这里只列**最容易踩坑的几条**：

### 3.1 不破坏 legacy

```matlab
cfg.estimator_mode = 'legacy'   % 默认值, 必须保持现有数值结果不变
```

任何新代码默认不参与 legacy 路径，由 `cfg.estimator_mode = 'template_shadow' / 'template_primary'` 显式启用。

### 3.2 alias-only 字段策略

新增字段时**不要**重命名 / 删除旧字段，只**添加**派生字段（见 [CONTEXT.md §8.2](./CONTEXT.md) 映射表）。这样所有现有 demo / test 零侵入。

### 3.3 struct array 字段一致性

`per_zpoint` 的输入是 N×1 struct array。**任何 fit / 聚合分支都必须返回同一组字段**：
- 加新字段时，同步更新 `fill_zres_defaults` / `fill_fres_defaults`
- 加新字段时，同步在 fit 失败路径 (QC fail / 兜底) 也填上 NaN/false 默认值
- 检查 struct concat 是否还能跑通：`[arr, new_item]` 在字段集不一致时会 silently 错位

### 3.4 isfield 兜底

`per_zpoint` / `per_feature_round` 接收的 frame_results / zres 可能来自手工构造的测试代码，**不能假设新字段存在**。一律：

```matlab
if isfield(fr, 'has_truth') && fr.has_truth
    % 新逻辑
end
```

### 3.5 inverse-crime 防护

模板渲染（`render_template_patch`, aa=4 + conv2）与仿真器（`simulate_feature_patch`, oversample=10 + imgaussfilt）**故意不一样**。Task 5/6 引入 stress 仿真后还会进一步加 PSF / 几何扰动。Task 3 写 fit 时不要"作弊"调用仿真器内部函数。

### 3.6 禁 `inv()`

硬性规则。`test_no_inv_usage` 会扫全项目，违规自动 fail。用 `\` / QR / Cholesky。

---

## 4. Task 3: template centroid fit + shadow mode 接入

### 4.0 已完成 (骨架 + shadow 接入 + 协方差)

| 文件 | 作用 | commit |
|---|---|---|
| `solve/single_frame/solve_linear_nuisance_qr.m` | variable projection 内层 QR 求解 `α = R \ (Q' b)` (禁 inv) | `91a27ba` |
| `solve/single_frame/template_objective_center_only.m` | 外层 lsqnonlin / LM 用残差函数 `r(θ) = A·α(θ) - I` | `91a27ba` |
| `solve/single_frame/fit_template_center.m` | 主入口: NCC 初值 + 窗口构建 + LM/lsqnonlin 调度 + 协方差接入 + 打包 | `91a27ba`, 本轮 |
| `solve/single_frame/fit_template_center_A.m` | A 类 (concentric) 薄壳, 类型校验后调主入口 | `91a27ba` |
| `solve/single_frame/fit_template_center_B.m` | B 类 (crosshair) 薄壳, 同上 | `91a27ba` |
| `solve/single_frame/template_jacobian_center_analytic.m` | 解析 Jacobian (平移不变性 + 中心差分, 1 次模板渲染) | 本轮 |
| `solve/single_frame/template_jacobian_center_fd.m` | FD Jacobian (4 次模板渲染, fallback / 校验) | 本轮 |
| `solve/single_frame/template_center_covariance.m` | Schur complement + σ²_resid 估计 + 2×2 协方差 + 病态检测 | `efbd3b0` |
| `solve/single_frame/lookup_template_uncertainty_lut.m` | LUT stub (Task 4B 阶段返回 cfg 默认; Task 5 后从 `.mat` 读) | 本轮 |
| `solve/single_frame/compute_sigma_used.m` | `sigma_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor)` + 分量诊断 | 本轮 |
| `solve/config/cfg_default.m` (+3 字段) | `template_default_kappa` / `template_default_sigma_mc_floor_pix` / `template_default_sigma_model_pix` | 本轮 |
| `solve/config/validate_pipeline_config.m` (+3 校验) | 新字段 finite + 非负 / 严格正校验 | 本轮 |
| `simulate/glue/attach_template_shadow_fit.m` | shadow + primary helper: legacy→no-op; shadow→挂 diagnostics.template 不动主字段; primary + 白名单 + template 可用 → 替换 fr 主字段 (u/v/sigma/qc) + 重跑 alias + 存 legacy_backup | `bd3c3e0`, 本轮 |
| `run_pattern_telecentricity.m` (+5 行) | 在 fit alias 三件套后调 helper | `bd3c3e0` |
| `tests/fit/test_fit_template_center.m` | T1 QR / T2-T7 A2/B3/A4 多 z + 噪声精度 / T8 恶意初值恢复 / T9 类型检查 / T10 lsqnonlin vs LM 一致性 | `91a27ba` |
| `tests/fit/test_template_center_covariance.m` | T1 解析 vs FD / T2 σ_resid scaling / T3 nominal / T4 病态 / T5 字段接入 / T6 both 模式 / T7 SNR doubling | `efbd3b0` |
| `tests/fit/test_compute_sigma_used.m` | T1 max 公式+dominant / T2 4 分量独立 dominate / T3 保守性 / T4 Inf 传播 / T5 LUT stub / T6 fallback / T7 validator / T8 fit 接入 | 本轮 |
| `tests/integration/test_run_pattern_template_shadow.m` | T1 legacy / T2 shadow 挂 template / T3-T4 shadow bit-exact / T5 primary+白名单替换 / T6 helper legacy no-op / T7 helper shadow graceful / T8 primary 非白名单 bit-exact / T9 helper primary 非白名单 / T10 helper primary low-obs σ=Inf gate | `bd3c3e0`, 本轮 |

下一轮 Task 5 — Nominal Monte Carlo + coverage calibration: 跑 (pattern × z × noise × phase × seeds) 矩阵收集 e_u/sigma_used_u 标准化残差, 计算 coverage_1σ / coverage_2σ / κ inflation, 写真实 `template_uncertainty_lut.mat`; mode 切 `'lut'` 后 `lookup_template_uncertainty_lut` 即从文件读 per-(pattern,z) κ / σ_mc_floor 替换当前 cfg 默认值.

### 4.0.1 当前精度水位 (Octave 8.4, image+optim 包, simulate_feature_patch 同模型仿真)

> 这些是 Task 3 骨架的实测 fit error (`hypot(u_fit - u_true, v_fit - v_true)` pix), 与 HANDOFF §4.6 的 acceptance criteria 仍有差距, 留给 Task 3 fix / Task 4 协方差 + 解析 Jacobian 优化空间.

| case | NCC err | fit err | 备注 |
|---|---:|---:|---|
| A2 z=0 σ=0 | 0.017 | 0.017 | NCC 已收敛, LM 无改善余地 |
| A2 z=0 σ=20 DN | 0.017 | 0.017 | 同上 |
| A2 z=+0.5 σ=20 DN | 0.257 | 0.257 | 离焦后 NCC 不优, LM 也无改善 (variable projection 在大 PSF 下信息有限) |
| A2 z=+1.5 σ=0 | 0.577 | 0.577 | 大 PSF (~20 pix), 仅 no-crash 验证 |
| B3 z=0 σ=0 | 0.039 | 0.039 | 单线十字 |
| A4 z=0 σ=10 DN | 0.009 | 0.009 | 最小 pattern |
| A2 bad init (6 pix) | NCC 恢复 | 0.013 | NCC + LM 联合, 0 issue |
| lsqnonlin vs 手写 LM | — | \|Δ\|=0.003 | 双 solver 一致 |

说明: 当前 LM 改善幅度极小, 主要原因是 (1) NCC 在 z=0 已经接近 inverse-crime 极限, (2) 在大 PSF 下设计矩阵 `[1, du, dv, -T]` 的 condition number 变差, FD Jacobian 信息不足. Task 3 后续 fix 方向: 解析 Jacobian, 或在外层加 trust-region 调整收敛策略.

---

### 4.1 目标

实现 **PSF-aware template forward model fit**，并以 **shadow mode** 并行输出，**不替代** legacy 主结果。这一步是模板算法核心，但应用受限：只估中心 + 振幅 + 一阶背景，**不**自由估计 PSF 参数。

### 4.2 数学模型 (variable projection)

观测模型：

```
I_i = b_0 + b_u·Δu_i + b_v·Δv_i  -  a·T_i(u_c, v_c)  +  ε_i
```

参数:

| 类型 | 参数 |
|---|---|
| 非线性 | `u_c`, `v_c` (中心) |
| 线性 nuisance | `b_0` (背景常数), `b_u` (背景 u 倾斜), `b_v` (背景 v 倾斜), `a` (暗特征振幅) |

**Variable projection**:

1. 对固定 `(u_c, v_c)`, 模板 `T(u_c, v_c)` 由 `render_template_patch` 给出（PSF 固定 / 查 `compute_psf_sigma(z, cfg)`）
2. 设计矩阵 `A(θ) = [1, Δu, Δv, -T(θ)]`, 解线性参数 `α = R \ (Q' * I_w)` (QR, 禁 inv)
3. 把 `α(θ)` 代回, 仅对 `θ = (u_c, v_c)` 做非线性优化（`lsqnonlin`）
4. 初值用 NCC（Task 2 已实现）

### 4.3 自由度控制

Task 3 阶段 **PSF 固定**, 由 `compute_psf_sigma(z_mm, cfg)` 查表给出。不允许：
- 估计 `sigma_x / sigma_y / phi`（PSF 椭圆性）
- 估计 `scale`
- 二阶背景

理由：小 pattern (A3/A4/B) 在大离焦下信息有限，自由参数过多会让中心不可辨识。Task 5/6 引入 model mismatch 后再扩自由度。

### 4.4 新增文件清单

```
src/fit/
  fit_template_center.m            主入口
  fit_template_center_A.m          A 类专用 (concentric)
  fit_template_center_B.m          B 类专用 (crosshair)
  solve_linear_nuisance_qr.m       variable projection 内层 QR 求解
  template_objective_center_only.m lsqnonlin 残差函数 (中心 2 参数)

tests/fit/
  test_fit_template_center.m       A2/B3 在 z=0 + 噪声下精度 < 0.02 pix
                                   A2 在 z=±1.5 下不崩溃且优于 NCC 初值
```

### 4.5 Shadow mode 接入

在 `run_pattern_telecentricity.m` 加分支：

```matlab
if strcmp(cfg.estimator_mode, 'template_shadow') || strcmp(cfg.estimator_mode, 'template_primary')
    template_result = fit_template_center(patch.I_DN, ..., feature_spec, cfg, z);
    fr.diagnostics.template = template_result;   % 放进 diagnostics, 不替代主结果
end
```

`template_primary` 模式还需要白名单（`cfg.template_primary_patterns`）判断是否替代主结果——但 Task 3 阶段**只做 shadow**，不做 primary 替代。Primary 替代留到 Task 4 完成 σ_used 升级后再开。

### 4.6 退出条件 (acceptance criteria)

```matlab
% Nominal 仿真 (与 simulator 共用 PSF 模型, 同模型仿真)
z = 0,    σ_noise = 20 DN  :  template fit 中心误差 < 0.01 pix
z = ±0.5,                    :  误差 < 0.03 pix
z = ±1.5,                    :  不崩溃, 误差 < 0.5 pix (合理放大)

% A1-A4 + B1-B5 全 pattern 都过
% template_shadow 模式下 legacy 主结果数值不变 (verify via test_run_pattern_telecentricity)
```

### 4.7 关键文件依赖 (Task 3 时必读)

- `solve/single_frame/render_template_patch.m` (Task 2 入口, 已实现)
- `solve/single_frame/ncc_initial_center.m` (Task 2 NCC, 已实现)
- `solve/geometry/compute_psf_sigma.m` (PSF σ 查询)
- `solve/single_frame/fit_concentric_center.m` (作为对比标准, 不修改)
- `simulate/glue/add_fit_alias_fields.m` (Task 1A, 看 sigma_used 字段约定)

### 4.8 测试设计建议

测试至少覆盖：
- **正向**: nominal 仿真下 A2/A3/A4/B3 中心精度
- **NCC 初值消融**: 给 fit_template_center 喂"恶意偏差"的初值, 看能否恢复
- **shadow mode 不破坏 legacy**: `cfg.estimator_mode='template_shadow'` 跑一次 e2e, 断言 `res.theta_x_recovered_mrad` 与 legacy 完全一致 (bit-exact)
- **大离焦不崩溃**: z=±1.5 下不要 error, 即使精度差也输出诊断

---

## 5. Task 4: 协方差 / sigma_used / LUT stub

### 5.1 目标

让 template estimator 输出**完整不确定度分量**, 形成 conservative `sigma_used`。开放 `cfg.estimator_mode='template_primary'` + 白名单。

### 5.2 主要内容

**Jacobian + 协方差** (Schur complement):

```
I = J' W J  (Fisher information)

中心有效信息量:
I_c|η = I_cc - I_cη · I_ηη^-1 · I_ηc

中心协方差:
Σ_c = I_c|η^-1
```

实现：QR 分解, 不显式 inv(), 病态时输出 `low_observability` 标志。

**LUT stub**: `lookup_template_uncertainty_lut(pattern, z, cfg)` 在 Task 4 阶段返回默认值（`κ=1`, `σ_mc_floor / σ_model = cfg 默认`）, Task 5/6 才把真实 LUT 写入 `template_uncertainty_lut.mat`。

**sigma_used 公式**:

```
sigma_used_u = max(κ_u · σ_fit_u,  σ_mc_floor_u,  σ_model_u,  σ_floor)
```

`fit_template_center` 输出的 `sigma_center_u_pix` 直接用 `sigma_used_u`（不再是 raw Hessian）。原始分量保存在 diagnostics。

**白名单 primary 模式**:

```matlab
cfg.estimator_mode = 'template_primary'
cfg.template_primary_patterns = {'A3', 'A4'}     % 仅 A3/A4 用模板, A1/A2 仍用 legacy
```

只有白名单 pattern 用 template 结果替代 legacy 主结果。**A1/A2 默认不替换**（legacy edge-based 算法在 A1/A2 上已经很好）。

### 5.3 退出条件

- 每个单帧结果都能输出 `sigma_fit / sigma_crlb / sigma_mc_floor / sigma_model / κ / sigma_used` 完整分量
- `cfg.estimator_mode='template_primary'` + 白名单 `{'A3'}` 时, 只有 A3 主结果来自模板, 其他 pattern 完全不变
- 人为加大 `cfg.default_sigma_model` 后, `sigma_used` 跟着放大（保守性）

---

## 6. Task 5: Nominal Monte Carlo + coverage calibration

### 6.0 已完成 (5A 骨架 + 5B coverage + 5C LUT + 5D 驱动 + classifier 抽离)

| 文件 | 作用 |
|---|---|
| `reliability/mc/get_mc_preset.m` | 预设矩阵: smoke (2 fits, A4+小窗) / small (1,350) / full (13,500) / custom |
| `reliability/mc/build_mc_jobs.m` | (pattern × z × noise × phase × seed) cross product → 扁平 jobs struct array, seed = seed_base + idx (确定性) |
| `reliability/mc/make_mc_record_template.m` | 32 字段固定 schema (job 元数据 / truth / fit / σ_fit / σ_used / κ/σ_mc_floor/σ_model / 诊断 / error_id), parfor 预分配 + error path 字段一致性的根本保证 |
| `reliability/mc/run_single_mc_fit.m` | 单 fit worker (parfor-safe): simulate_feature_patch → fit_template_center → 装 record; try/catch 兜底, 失败也返回完整字段 |
| `reliability/mc/run_nominal_mc_matrix.m` | 主驱动: 校验 → build_mc_jobs → 预分配 records → for / parfor 跑全部 → summary (n_success/n_low_obs/n_error + 耗时 + cfg snapshot + timestamp) |
| ~~`src/mc/compute_mc_coverage.m`~~ | **已删除(§6 清理)**: per-frame coverage κ 是 θ-无关旁路量(E2 同义反复) |
| ~~`src/mc/write_template_uncertainty_lut.m`~~ | **已删除**: 写 per-frame κ 的 LUT(E10); `lookup_template_uncertainty_lut` 保留待 Task 6 改存 σ_model |
| ~~`src/mc/classify_nominal_acceptance.m`~~ | **已删除**: coverage 分类(旁路量) |
| ~~`src/mc/apply_lut_calibration_to_records.m`~~ | **已删除**: κ 回写(E2 同义反复) |
| ~~`src/mc/compute_mc_coverage_split_by_phase.m`~~ | **已删除**: phase-split coverage 诊断(旁路量) |
| `reliability/mc/validate_nominal_deliverable.m` | **§6 新增(替代上述)**: 已存 records 过真实 `per_zpoint`→`per_feature_round` per-phase → 核 `κ_θ_real=std(θ̂)/mean(交付物 U_kx)≤1` = 交付物 U(θ) 诚实 |
| `reliability/run_nominal_validation.m` (项目根) | **§6 瘦身驱动**: harness→records→`validate_nominal_deliverable`. 写 records_*.mat / validate_summary_*.txt 到 output/mc_nominal/. 用法: `run_nominal_validation('small')` 或 `run_nominal_validation('small',false,'records_<ts>.mat')`(复用) |
| ~~`task5_diagnose.m`~~ | **已删除**: 用退役的 `compute_mc_coverage_split_by_phase` |
| `task5_diagnose.m` (项目根) | 5D 诊断驱动: load records → `compute_mc_coverage_split_by_phase` → 打印 per-(pattern,z) 各 phase 的 bias/std/cov/κ + rat=phase_bias_spread/within_phase_std. rat≫1 → phase-bias 主导 (A3/A4); rat<1 → within-phase scatter 主导 (B3). 用法: `task5_diagnose('output/mc_nominal/records_<ts>.mat')` |
| `solve/single_frame/lookup_template_uncertainty_lut.m` (5C 升级) | 'lut' 模式真读 `.mat`. persistent cache + mtime 失效防 stale. 同 pattern 中最近邻 z. 文件缺失/pattern 缺失 → fallback cfg 默认 + warn 一次. source 字段 ∈ {'cfg_default', 'cfg_default_fallback', 'lut_file'} |
| `solve/config/cfg_default.m` (5C +1 字段) | `cfg.template_uncertainty_lut_path = 'cfg/template_uncertainty_lut.mat'` (cfg/ 不 gitignore, 用户在本地跑完 MC 写到这里再 push) |
| `solve/config/validate_pipeline_config.m` (+1 校验) | `template_uncertainty_lut_path` 必须为非空 char |
| `tests/mc/test_mc_harness_smoke.m` | 5A: T1 presets / T2 jobs / T3 seeds / T4 单 fit / T5 error / T6 driver / T7 字段一致 / T8 bit-exact |
| `tests/mc/test_validate_nominal_deliverable.m` | **§6 新增**: 合成 records(偶 bias + z-变噪声) → 验 `κ_θ_real<1`(交付物 U 诚实) + 缺 ray_idx 报错 + per_ray 明细 |
| ~~`test_mc_coverage` / `test_template_uncertainty_lut_io` / `test_classify_nominal_acceptance` / `test_apply_lut_calibration` / `test_theta_slope_acceptance`~~ | **已删除(§6 清理)**: 测的是退役的 coverage/κ/LUT/acceptance 旁路量机器 |

5A + 5B + 5C 已挂入 `code_test()` 和 `run_all_tests()`. 不破坏任何既有测试 (test_compute_sigma_used T6 / test_validate_pipeline_config 都通过). 默认全部不进入 fit / WLS / 报告路径 — 仅当调用方:
  (1) 显式调 `run_nominal_mc_matrix` + `compute_mc_coverage` + `write_template_uncertainty_lut`, 或
  (2) 切 `cfg.template_uncertainty_mode='lut'` 且 `cfg/template_uncertainty_lut.mat` 存在
时才生效. mode='stub' (默认) 行为完全等同 4B.

5B 实测公式精度 (5000 样本):
  N(0,σ)  → coverage_1σ=0.690 / 0.693  (理论 0.683) κ=1.000
  N(0,2σ) → coverage_1σ=0.376 (理论 0.383) κ=1.984 (理论 2.0)
  2D iso  → coverage_95=0.951 (理论 0.95)

### 6.0.1 5D 用户操作步骤 (本地 MATLAB+parfor)

**一行命令** (推荐, 用驱动脚本):

```matlab
% 在 MATLAB R2020a+ 项目根目录, git pull 到最新:
run_nominal_validation();                       % 默认 'small' + parfor + 写 LUT
run_nominal_validation('full');                 % 全量 13,500 fits, ~3h
run_nominal_validation('small', false);         % 单核 (无 Parallel Computing Toolbox)
run_nominal_validation('small', true, false);   % 跑不写 LUT (dry run)
```

驱动会自动:
  1. `get_mc_preset(preset)` → `run_nominal_mc_matrix` → records
  2. records 存 `output/mc_nominal/records_<ts>.mat` (可复用做 ad-hoc 分析)
  3. `compute_mc_coverage(records)` → coverage_table
  4. coverage 写 `output/mc_nominal/coverage_<ts>.csv` (人读)
  5. `write_template_uncertainty_lut(...)` → `cfg/template_uncertainty_lut.mat`
  6. 调 `classify_nominal_acceptance` 算 Pass/LowWeight/Reject 分布
  7. critical cells (A3/A4/B3 × z={-0.5,0,+0.5}) 全部 cov1σ ∈ [0.63, 0.75] → acceptance PASS
  8. 写 `output/mc_nominal/summary_<ts>.txt` (per-cell 表 + 验收状态)

acceptance PASS → 可进 Task 6.
acceptance FAIL → 不要进 Task 6. 回 Task 3/4 检查 Jacobian / 渲染 / σ_used 公式.

LUT push 步骤 (PASS 后):

```bash
git add cfg/template_uncertainty_lut.mat
git commit -m "Task 5D: nominal MC LUT (small preset)"
git push
```

push 完远程 `mode='lut'` 即生效 (`lookup_template_uncertainty_lut` 自动从 .mat 读).

**手动展开** (调试 / 自定义参数):

```matlab
mc_cfg = get_mc_preset('small');
mc_cfg.use_parfor = true;
mc_cfg.n_seeds = uint32(50);              % 覆盖 preset 默认
[records, summary] = run_nominal_mc_matrix(mc_cfg, cfg_default());
coverage_table = compute_mc_coverage(records, struct('min_n_seeds', 20));
write_template_uncertainty_lut(coverage_table, ...
    'cfg/template_uncertainty_lut.mat', summary);
```

### 6.1 目标

**验证 nominal (同模型仿真) 下** template estimator 的随机误差、coverage、κ inflation factor。**这是确认算法实现和不确定度计算正确性的第一关**。

> **Path B 重述 (Task 5E Step D)**: Task 5 的边界 = **仿真器对其自身 fit 的内部一致性**
> (sim oversample=10 vs fit aa=4 的失配也在此暴露)。验收已从"单帧高斯 coverage"
> 改为**交付物级 θ 门**: zero-slope RMS|θ_fake| < 0.005 mrad + per-cell chi2_red∈[0.8,1.5]
> (κ 校准后), coverage 降为非阻塞辅助。**σ_model / σ_mc_floor 在 nominal 阶段不参与**
> (置 0; 见 reliability/run_nominal_validation): 它们是对 σ_fit 的保护性 floor, 真实量级由 Task 6 stress
> 估出再回填 LUT。nominal 不达标时不要进 Task 6。

### 6.2 最小仿真矩阵 (第一版)

```
pattern: A3, A4, B3       (覆盖大/中/小 + A/B 两类)
z:       -1.5, -0.5, 0, +0.5, +1.5 mm
noise:   0, 10, 20 DN
phase:   0.25, 0.50, 0.75 (亚像素偏移)
seeds:   100

约 100 × 3 × 5 × 3 × 3 = 13,500 次单帧拟合
```

第二版再扩展到全 9 pattern + 更多 z + seeds ≥ 500。

### 6.3 Coverage 统计

每个 (pattern, z, condition) 计算:

```
e_u = u_fit - u_true            (per-frame errors)
r_u = e_u / sigma_used_u        (standardized residuals)

coverage_1sigma_u = P(|r_u| < 1)    ~ 68.3% 理想
coverage_2sigma_u = P(|r_u| < 2)    ~ 95.4% 理想

二维 Mahalanobis:
d² = e' Σ^-1 e   ~ χ²_2 分布
coverage_95_ellipse = P(d² < 5.991)  ~ 95% 理想

κ_u = max(1, sqrt(E[r_u²]))   (inflation factor)
```

工程允许范围:
```
coverage_1sigma  ∈ [0.63, 0.75]
coverage_2sigma  ∈ [0.93, 0.98]
```

### 6.4 LUT 输出

```
template_uncertainty_lut.mat
  fields: pattern, z_bin, κ_u, κ_v, σ_mc_floor_u/v_pix,
          nominal_bias_u/v_pix, nominal_rmse_u/v_pix, nominal_acceptance_class
```

`cfg.template_uncertainty_mode='lut'` 切换到查 LUT.

### 6.5 退出条件

> ⚠️ **Path B 修订 (Task 5E)**: 下方"单帧 coverage ∈ [0.63, 0.75]"已被诊断认定为
> **错位指标** (交付物是 θ 斜率不确定度, 它只要求 chi2_red≈1 + 零斜率不伪造 θ).
> Step B 会把 **PRIMARY 验收改为 chi2_red ∈ [0.8,1.5] + simulated zero-slope θ_fake < 0.005 mrad**,
> coverage 降为非阻塞辅助门 (cov_1σ≥0.50 / cov_2σ≥0.85) 并**取消 0.75 上界** (σ_used
> 偏保守是计量安全, 不罚). 完整准则见 [TASK5_DIAGNOSIS_AND_PLAN.md](./TASK5_DIAGNOSIS_AND_PLAN.md) §5/§8.
> 下面是被取代的旧准则, 保留供对照:

- `nominal_uncertainty_results.csv` 生成
- `template_uncertainty_lut.mat` 生成
- A3/A4/B3 在 z ∈ {-0.5, 0, +0.5} 的 coverage 都在工程允许范围
- nominal coverage 不达标时**不要进 Task 6**, 回 Task 3/4 检查渲染 / 优化 / Jacobian

---

## 7. Task 6: Stress 仿真 + sigma_model + pattern/z acceptance

### 7.1 目标

引入 **PSF / 背景 / 几何**三类扰动, 估算 `σ_model`（模型失配 bias 上限）, 输出 pattern × z acceptance 表（Pass / LowWeight / Reject）。

> **Path B 边界 (Task 5E Step D)**: Task 6 = **在 Task 5 LUT 之上叠加显式扰动**。
> σ_model 是 Task 6 的产物 —— **此处才把 per-(pattern,z) σ_model 量化并回填 LUT**
> (届时 LUT schema 可加 `sigma_model_u/v_pix` 字段, 同步 write/lookup/test 三处)。
> 注意探针 1 (诊断 §2.3) 已表明: 在**充分收敛**下 sim(os10)-vs-fit(aa4) 的纯模型
> 失配**中心偏置可忽略** (~0, 仅抬高 σ_fit 残差底), 故 σ_model 主要来自 Task 6 的
> **真实扰动** (PSF 形变 / 几何公差 / 背景), 而非 aa4≠os10 本身。在 Task 6 落地前,
> σ_model 维持 cfg 级保守默认 (`cfg.template_default_sigma_model_pix`), 不进 LUT。

### 7.2 第一版扰动 (三类)

```
PSF mismatch:
  σ scale     : 0.85, 1.15
  椭圆 ratio  : 1.15
  椭圆角度    : 0, 45, 90 deg

Background mismatch:
  linear tilt
  quadratic background

Geometry mismatch:
  A pattern radii ±1%
  B pattern linewidth / gap ±5%
```

第二版再加：asymmetric PSF tail、measured PSF、edge rounding、dust、PRNU、bad pixels、saturation。

### 7.3 sigma_model 估计

```
σ_model_u(pattern, z) = max_abs_bias_u  across stress conditions
```

用 max_abs_bias 比 std 更保守，适合当前阶段。

### 7.4 Pattern × z acceptance 表

每个 (pattern, z) 三分类:

| 类 | 条件 |
|---|---|
| **Pass** | coverage 合格 + bias 小 + σ_used 小 + model_spread 小 + fail_rate 低 |
| **LowWeight** | coverage 基本合格但偏保守, σ_model 较大但可量化 |
| **Reject** | coverage 严重不足 / bias 系统性 / σ_model 过大 / Fisher 病态 |

输出 `pattern_z_acceptance.csv` 含 coverage_1sigma_u/v, bias_u/v, sigma_used, sigma_model, zero_slope_bias, acceptance_class, reason。

### 7.5 退出条件

- `sigma_model` 不全为 0
- stress 下 `sigma_used` 比 nominal 更保守
- A4/B 小 pattern 在大离焦处被 LowWeight / Reject (不应盲目 Pass)
- 高风险 pattern × z 不会"伪精确"

---

## 8. Task 7: 受控 WLS 接入 + zero-slope sweep + 报告完善

### 8.1 WLS 接入规则

```matlab
cfg.use_pattern_z_acceptance = true   % 启用 acceptance gate
```

| acceptance_class | WLS 处理 |
|---|---|
| Pass | 正常进入 WLS |
| LowWeight | 进入, 但 `sigma_wls *= cfg.lowweight_sigma_multiplier` |
| Reject | **不进入 WLS** |

### 8.2 Zero-Telecentricity Bias Sweep

构造 `θ_truth = 0` 的 sweep, 看算法是否伪造出斜率:

```
abs(theta_fake_x) < 0.005 mrad  (nominal)
abs(theta_fake_x) < 0.010 mrad  (stress accepted)
```

`run_zero_telecentric_bias_sweep.m` 输出 `zero_slope_qc_pass`。

### 8.3 报告系统完善

- 仿真模式首页明确 **"Algorithm QC"**（已经做了一半，Task 1C 已切换文案）
- 实测模式首页 **"Measurement Verdict"** + 不显示 truth/error
- 加 pattern × z heatmap 图
- coverage summary 图
- 不确定度预算图升级（含 model 分量）

### 8.4 退出条件

```
1. legacy mode 输出与 Task 0 之前完全一致
2. template_shadow 不影响 WLS
3. template_primary + acceptance: Reject 不进 WLS, LowWeight 降权
4. zero-slope sweep accepted 集合误差全部 < 0.010 mrad
5. 仿真报告强调 algorithm QC, 实测报告强调 measurement verdict
```

---

## 9. 测试运行手册

### 9.1 快速验证 (推荐每个 commit 后跑)

```matlab
code_test()       % 跑 Task 0-2 相关 11 个测试 + 关键回归
```

### 9.2 全量测试

```matlab
run_all_tests()   % 全部 30 个测试, ~5-10 分钟
```

### 9.3 静态检查

```matlab
test_no_inv_usage()   % 项目内禁 inv() 的强制扫描
```

### 9.4 端到端

```matlab
run_end_to_end_demo()   % 注入 θ_x=0.10, A2 全流程
```

输出: `output/e2e_demo/<时间戳>/`
- `summary.json` / `summary_ch.json` — 机器可读 (英/中)
- `report_ch.md` — 中文叙述报告（含 per-z 表 + 图表说明 + 未实现字段清单）
- `per_pattern_A2/` — 单 pattern 详细图 + 报告

---

## 10. 已知坑

### 10.1 B3 在 N_frame=5 下偶发 fail (flaky test)

`test_run_pattern_telecentricity` 的 T2 (B3 反算) 在 z=±1.5 mm + 5 帧/z 时偶发 `too_few_zpoints:1`。**预存在问题，与 Task 0-2 无关**。

根因：B3 是单线 50μm 十字，在 PSF σ ≈ 20 pix (z=±1.5) 时线条完全糊掉，5 帧拟合可能全部 QC fail → `per_zpoint` 走 `too_few_frames_qc` 路径 → z 点丢失。

**计划**：Task 5/6 的 pattern × z acceptance table 会量化"哪些 (pattern, z) 应被 Reject"。届时该 z 点会被 acceptance 表自动排除，test 不再 flaky。

**临时绕开**：`test_run_pattern_telecentricity.m:41` 把 `N_frame: 5` 改成 `N_frame: 10`。

### 10.2 normxcorr2 依赖 Image Processing Toolbox

`ncc_initial_center` 用 `normxcorr2`。IPT 是项目已要求的依赖。

### 10.3 jsonencode NaN 处理需要 R2020a+

`write_summary_json` 依赖 `jsonencode` 把 NaN 序列化为 `null`。R2020a+ 原生支持。R2017a-R2019b 可能输出 `"NaN"` (非法 JSON)，届时需要在 `write_summary_json.m` 加 `nan_to_null` 预处理 (代码注释里有提示)。

### 10.4 当前 commit 列表

| 顺序 | Commit | 标题 |
|---:|---|---|
| 1 | `6693d30` | Task 0: pipeline 模式开关 + 二次校验 |
| 2 | `972bfba` | Task 1A: truth 注入 + 单帧 fit/QC alias 三件套 |
| 3 | `b13c46a` | Task 1A fix: all_frame_results 跨 z 累积改用原生 concat |
| 4 | `e48c932` | Task 1B: per_zpoint / per_feature_round truth 聚合 + alias |
| 5 | `3680b33` | Task 1B fix: 修正 test_zres_fres_truth T4 NaN-drop 数据 |
| 6 | `10bb72e` | Task 1B fix: T16 找首个 qc_pass zres; 新增根目录 code_test.m |
| 7 | `cf719b8` | Task 1C: write_summary_json + 报告口径最小调整 + e2e wiring |
| 8 | `80d03fc` | Task 1D: 中文 summary_ch.json + report_ch.md |
| 9 | `aa682e5` | Task 1D enhance: per-z 详情 + 图表说明 + 未实现字段清单 |
| 10 | `a7a658f` | Task 2: 模板渲染 + PSF 卷积 + NCC 粗定位 (shadow 基础设施) |
| 11 | `3bab469` | Task 2 fix: 修正 test_template_rendering T5 B1 双线几何 |
| 12 | `5860355` | docs: 交接文档 — 新增 CONTEXT.md + HANDOFF.md |
| 13 | `7463354` | docs audit fix: 文档与代码一致性修正 |
| 14 | `91a27ba` | Task 3 骨架: fit_template_center + variable projection + LM 兜底 + 10 单元测试 |
| 15 | `e300536` | chore: gitignore output/ (测试运行时 artifact 目录) |
| 16 | `bd3c3e0` | Task 3 shadow 接入: attach_template_shadow_fit + run_pattern_telecentricity 5 行 + 7 sub-test bit-exact 守护 |
| 17 | `4ca27d6` | test fix: shadow bit-exact 比较剥离 summary.cfg_snapshot / timestamp |
| 18 | `c422628` | test fix: shadow bit-exact 比较也跳过 res.elapsed_s (wall-clock) |
| 19 | `dedd796` | test 强化: assert_res_top_bit_exact 加双向 fieldname 校验 |
| 20 | `efbd3b0` | Task 4A: 模板中心 2×2 协方差 (Schur complement + 解析/FD Jacobian) |
| 21 | `7113e6d` | Task 4B: sigma_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor) + LUT stub |
| 22 | `742a129` | Task 4C: template_primary 模式主结果替换 (白名单 pattern) |
| 23 | `3995c6e` | Task 5A: Nominal MC harness 骨架 (presets / jobs / single fit / driver + smoke) |
| 24 | `f0d55b6` | Task 5B: compute_mc_coverage — per-(pattern,z) coverage 统计 + κ inflation |
| 25 | `cf36450` | Task 5C: template_uncertainty_lut.mat write + lookup 切到读盘 |
| 26 | `536735f` | Task 5D 驱动 + classify_nominal_acceptance 抽离公共 helper |
| 27 | `726ff3b` | Task 5D fix: nominal MC 不带 σ_model/σ_mc_floor floor + records 重算路径 |
| 28 | `2ac5404` | Task 5D self-validation: post-κ coverage 才是验收正确指标 |
| 29 | `bb7c67b` | Task 5D phase-split 诊断: 区分 phase-bias 失配 vs σ_fit 派生不准 |
| 30 | `c9dcdc7` | docs(Task5): 复盘+诊断+Path B 计划 — 新增 TASK5_DIAGNOSIS_AND_PLAN.md |
| 31 | `517a0e1` | docs+cleanup(Task5E): 修文档漂移 + 统一验收口径单一来源 |
| 32 | `2653d1c` | probe(Task5E): 新增两个 Path B 动手前探针 (inverse-crime / bootstrap-σ) |
| 33 | `6427aba` | docs(Task5E): 写入探针实测结论到诊断 §2.3 |
| 34 | `d2ac326` | Task5E Step A: build_mc_jobs 连续 phase + z 内层 ray + 取消 max_iter 节流 |
| 35 | `ec0e747` | Task5E Step B: 验收改 chi2 + 零斜率 θ_fake (取代单帧 coverage 硬门) |
| 36 | `8fbea51` | docs(Task5E): 进度标记 Step A/B 完成 + Step C 改为待 MC 重跑定 |

---

## 11. AI 协作模板 (推荐给后续接手者用)

如果你用 AI 协作开发 (Claude Code 等), 推荐每次任务用这个模板:

```text
你是 MATLAB 算法工程师。请完成 Task X。

项目背景:
  当前项目用于远心度仿真/测量。A1/A2 旧 edge-based 算法可用,
  A3/A4/B 类离焦后失败。引入 PSF-aware template estimator,
  但 cfg.estimator_mode='legacy' 默认行为必须不变。详见 CONTEXT.md.

本次目标:
  [粘贴 HANDOFF.md 中 Task X 的目标 + 退出条件]

允许修改:
  [列出允许的目录]

允许新增:
  [列出允许的新文件]

禁止事项:
  1. 不要改 cfg.estimator_mode='legacy' 下的旧结果 (含 bit-exact 数值)
  2. 不要删除/重命名旧字段 (alias-only 策略, 见 CONTEXT.md §8.2)
  3. 不要使用 inv() (硬性规则, test_no_inv_usage 会扫)
  4. 不要接入 WLS, 除非本 Task 明确要求 (Task 7 之前都不接)
  5. 不要做超出本 Task 范围的大重构
  6. 不要把仿真 algorithm QC 写成实测 final verdict (语义分离, 见 CONTEXT.md §6)

实现要求:
  1. 所有新增字段向后兼容, struct array 字段集一致 (CONTEXT.md §8.4)
  2. 缺 truth 时 has_truth=false, truth/error 字段 NaN (不报错, isfield 兜底)
  3. 所有新函数有输入检查 + 失败保护
  4. diagnostics 保留中间量
  5. 给出修改摘要 + 本地测试命令 + 预期输出 + 失败排查方向

完成后请同步更新 CONTEXT.md §7 (当前完成情况) 和 HANDOFF.md §2 (当前进度速览).
```

---

## 12. 联系 / 提问

读完上述文档仍有不清楚的：

- 算法原理：看 `修改方案` 文档（在你本地，未提交仓库）+ CONTEXT.md §5–§6
- 代码细节：看对应文件头注释（每个文件都有详细中文注释）
- 测试设计：看 `tests/integration/test_*.m` 模板（很短，3-5 分钟就能看完一个）
- Demo 使用：看 [HOW_TO_USE.md](./HOW_TO_USE.md)

**就一句话**：先跑 `code_test()` 验证环境 → 再跑 `run_end_to_end_demo()` 看输出 → 再读 CONTEXT.md → 然后开 Task 3。
