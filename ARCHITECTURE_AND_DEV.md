# 代码结构 · 开发逻辑 · 步骤 (ARCHITECTURE_AND_DEV)

> 配套 [PROJECT_SPEC.md](./PROJECT_SPEC.md)（是什么/为什么/正确框架）与 [ERROR_LOG.md](./ERROR_LOG.md)（弯路）。
> 本文讲：**代码怎么组织、数据结构契约是什么、怎么开发、怎么测、审计后哪些该重构**。

---

## 1. 分层架构与数据流

```
solve/config/cfg_default.m  ── 所有阈值的唯一来源 (函数体禁魔法数)
        │
        ▼
simulate/core/    仿真侧: 渲染(oversample=10) → PSF(imgaussfilt) → 降采样 → 背景+噪声 → 12-bit
        │  patch.I_DN (uint16)
        ▼
solve/single_frame/  拟合侧: 单帧 → 质心 + 单帧协方差 σ_fit
        │  legacy: fit_feature_center → fit_concentric/ crosshair
        │  template: fit_template_center (varpro+QR+LM, 禁 inv) + template_center_covariance
        ▼  frame_result (u_c,v_c,σ_center,qc,truth alias,...)
solve/per_z/ + solve/telecentricity/  集成侧: per_zpoint(单z N_frame聚合) → per_feature_round(跨z WLS→θ±u)
        │         → compute_uncertainty_raw(k=2预算) → global_synth → combine_object_image_verdict
        ▼  res.verdict + summary.json + report_ch.md
reliability/mc/   Monte-Carlo 验证侧: harness 批量 records → validate_nominal_deliverable
                  (跑真实 per_zpoint→per_feature_round per-phase, 核 κ_θ_real≤1; 旧 coverage/κ/LUT 已退役)
simulate/{drivers,glue,report}  驱动 + truth/alias 粘合 + 报告      solve/viz + simulate/viz    demos/  tests/
```

**两个语义分离**（务必牢记）：
- **仿真 algorithm-QC**（有 truth/error/coverage）vs **实测 measurement-verdict**（无 truth）。由 `cfg.report_mode` 切。
- **per-measurement 随机不确定度**（Type A，进 u(θ)）vs **跨单元系统性**（Type B，σ_model，单列预算）。

---

## 2. 关键数据结构契约（字段集必须一致，见硬规则 §4.3）

| struct | 来源 | 关键字段 | 一致性保证 |
|---|---|---|---|
| `frame_result` | 单帧 fit + alias 三件套 | `u_c_pix/v_c_pix`, `sigma_center_u/v_pix`, `qc_pass`, `has_truth`, `u_true_pix`, `err_*`, `algorithm_qc_*` | `add_fit_alias_fields` / `add_algorithm_qc_alias_fields` / `attach_truth_snapshot` |
| `zres` (per z) | `per_zpoint` | `u_mean_pix`, **四类 σ**: `σ_*_mean_{repeat,fit,gate,wls}_pix`, `N_eff_*`, `has_truth`, `err_*_mean`, `qc_pass` | `fill_zres_defaults` 填齐所有 fail 路径 |
| `fres` (per pattern×round) | `per_feature_round` | `k_x/y`, `u_kx/u_ky`(**斜率不确定度**), `chi2_red_*`, `theta_*_raw_mrad`, `U_theta_*_{centroid,wls,model,total_k2}_mrad`, `has_truth`, `theta_*_truth` | `fill_fres_defaults` |
| `record` (MC) | `make_mc_record_template` / `run_single_mc_fit` | `pattern,z_mm,ray_idx,z_idx,frame_idx,seed`, `u_fit/v_fit`, `e_u/v`, `sigma_fit_*`, `sigma_used_*`, `kappa_*`, `success` | 32+字段固定 schema, error 路径也填齐 |
| `verdict`/`per_pattern` (nominal) | `validate_nominal_deliverable` | per-(pattern,axis) `std_theta_mrad/mean_U_mrad/bias_mrad/mean_chi2_red/kappa_real` | 真实链路 κ_θ_real（取代已删的 coverage_table） |

> **alias-only**：新增字段只加派生别名，不重命名/删旧字段（`u_c_pix`↔`u_fit_pix`，`sigma_center`↔`sigma_used`）。
> **isfield 兜底**：手工构造的 struct 可能缺新字段，一律 `if isfield(s,'has_truth') && s.has_truth`。

---

## 3. 核心模块清单（按层）

**simulation**：`simulate_feature_patch`(入口) · `render_feature_canvas`/`render_concentric_circles`/`render_crosshair` · `compute_psf_sigma`(PSF 物理, 偶对称) · `apply_PSF` · `add_background_and_noise`(亮度·DN·噪声·量化) · `build_feature_spec`。

**fit**：legacy `fit_feature_center`/`fit_concentric_center`/`fit_crosshair_center`/`extract_radial_edges` · template `fit_template_center`(主)/`_A`/`_B` · `solve_linear_nuisance_qr`(varpro) · `template_objective_center_only` · `template_jacobian_center_analytic`/`_fd` · `template_center_covariance`(Schur) · `compute_sigma_used` · `render_template_patch`/`ncc_initial_center`(Task2)。

**integration**：`run_pattern_telecentricity`(单pattern驱动) · `per_zpoint` · `per_feature_round`(WLS) · `wls_qr_fit`(内) · `fit_truth_slope_equal_weight` · `compute_uncertainty_raw`(预算) · `global_synth` · `combine_object_image_verdict` · `attach_template_shadow_fit`(shadow/primary 接入) · `validate_cfg`/`validate_pipeline_config` · `write_summary_json`/`write_chinese_report`。

**mc** (Nominal MC 验证)：**harness**(生成 per-frame records) `get_mc_preset` · `build_mc_jobs`(pattern→noise→ray(phase)→z→frame) · `make_mc_record_template` · `run_single_mc_fit` · `run_nominal_mc_matrix`；**验证** `validate_nominal_deliverable`(消费**真实** `per_zpoint`→`per_feature_round` per-phase，核 `κ_θ_real=std(θ̂)/mean(交付物 U_kx)≤1`)。根目录 `reliability/run_nominal_validation`(瘦身驱动: harness→records→validate)/`probe/`(诊断证据链)。
> **§6 清理已落地**：旧 coverage/κ/LUT/acceptance 机器(`compute_mc_coverage`/`write_template_uncertainty_lut`/`classify_nominal_acceptance`/`apply_lut_calibration_to_records`/`compute_theta_slope_acceptance`/`task5_diagnose`)已**删除**(E1/E2/E10/E13 确认为 θ-无关旁路量)。`lookup_template_uncertainty_lut` 保留(接交付物模板路径，Task 6 改存 σ_model)。

---

## 4. 开发硬规则（违反即错，部分有静态守护）

1. 变量名带单位后缀 `_pix/_um/_mm/_mrad/_DN`。
2. 阈值全走 `cfg`，函数体**禁魔法数**。
3. **禁 `inv()`**（用 `\`/QR/Cholesky）—— `test_no_inv_usage` 扫全项目守护。
4. `cfg.estimator_mode='legacy'` 默认行为**bit-exact 不变**（`test_run_pattern_template_shadow` 守护）。
5. 新增字段 **alias-only**；struct array **字段集一致**（成功/失败/兜底同字段，`fill_*_defaults` 填齐）。
6. `isfield` 兜底缺字段；显式 `rng(seed)`；12-bit uint16 ∈[0,4095]；1-based 坐标。
7. 不用 Statistics/Signal Toolbox（自实现 / `octave_compat/`）。
8. WLS 顺序：NaN删 → σ floor → w_sqrt → QR → rcond → beta → external scatter scaling。
9. 测试用 `assert`，不许"目视检查"；demo/test 首参 `output_dir_base` + `ensure_output_dir`。

---

## 5. 开发工作流与步骤（加一个功能/改算法）

1. **读** PROJECT_SPEC（懂交付物链路与正确框架）+ ERROR_LOG（别重蹈）+ 相关源码头注释。
2. **测试先行**：为新逻辑写**合成数据单测**（已知输入→已知输出，`assert`，秒级，不依赖真实 fit）。
   重负载真实 fit 的验证放 MATLAB（见 §6），单测层只放可秒级自测的合成验证。
3. **改代码**：守 §4 硬规则；legacy 路径 bit-exact；新字段 alias-only + `fill_*_defaults` 同步。
4. **自测**：Octave 跑 `code_test()` 相关子集 + `test_no_inv_usage()`。重负载（MC small/full）交用户 MATLAB+parfor。
5. **提交**：清晰 commit message（中文 OK）；推到指定开发分支；**不**自动建 PR。
6. **更新文档**：CONTEXT §7 进度 / HANDOFF §2 / 本组三文档相应处。

**分工现实**（本环境 Octave 单线程 512窗+512NCC ~30–80s/fit）：
- Octave（开发环境）：合成单测、smoke、解析/逻辑自检。
- MATLAB+parfor（用户）：small/full MC（数千次真实 fit）、探针重负载。

---

## 6. 测试体系

- `code_test()`：最近 Task 相关 ~20 个测试 + 关键回归（MATLAB <5min；Octave 部分慢）。
- `run_all_tests()`：全量。
- `test_no_inv_usage()`：禁 inv 静态扫描。
- MC 层快测（合成、秒级）：`test_mc_harness_smoke`（harness）/ `test_validate_nominal_deliverable`（§6 真实链路 κ_θ_real 口径）。
- 重负载验收脚本（**非单测**，MATLAB）：`run_nominal_validation('small'|'full')`（harness→records→`validate_nominal_deliverable`）。
- `probe/`：一次性诊断脚本（inverse-crime / bootstrap-σ），不进 code_test。

---

## 7. 审计后的重构 — ✅ 已落地（清理 commit；详见 ERROR_LOG §6 / §8）

> 目标(已达成)：让 nominal MC 验证**交付物真实 U(θ)**，退役脱节/同义反复的机器。

| 模块 | 原问题 | 处置(已完成) |
|---|---|---|
| `compute_theta_slope_acceptance` | 重实现斜率/SE，权重不一致 (E5) | **删**；由 `validate_nominal_deliverable` 消费真实 `per_feature_round` 的 `(θ̂,U_kx)` 算 κ_θ_real |
| nominal 驱动 `reliability/run_nominal_validation` | 只批量单帧 fit，不跑 per_zpoint/per_feature_round (E1) | **瘦身**：harness→records→`validate_nominal_deliverable`(每"测量"聚合 N_frame→per_zpoint→per_feature_round) |
| `compute_mc_coverage`(κ) / `apply_lut_calibration` / `_split_by_phase` / `task5_diagnose` | per-frame κ 同义反复 + 跨相位池化 (E2) | **删** |
| `classify_nominal_acceptance` / `write_template_uncertainty_lut` | coverage 分类 / 存 per-frame κ (E10) | **删**(writer)；`lookup_template_uncertainty_lut` 保留待 Task 6 改存 σ_model |
| `run_single_mc_fit` | 取消节流后大 |z| 慢 (E8) | 待办(Task 6 前可加 LM 迭代上界看门狗)；非 blocker |

**验证结论(已完成)**：真实链路 per-phase 跑出 `κ_θ_real=0.25–0.68 <1` → 交付物 U(θ) 诚实保守（§6）；偶 bias(pixel-locking)小且被 √chi2 缩放覆盖（E13）；A4 弃用。**nominal 三层验证全部完成**;Task 6: 本装置 θ σ_model≈0(见 TASK6_SIGMA_MODEL.md);Task 7: pattern×z acceptance gate(`lookup_pattern_z_acceptance` + 驱动接入, 默认 off) + `run_zero_telecentric_bias_sweep` 已落地。**七个 Task 完成**。
