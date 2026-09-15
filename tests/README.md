# tests/ — 测试清单与用途

> **每个测试"在验证什么"一目了然。** 两档运行:
> - **`code_test()`** — 核心回归 **19 项**(承重测试 ★ + 基础守护 + 端到端/独立性)。日常开发跑这个。
> - **`run_all_tests()`** — 全量(自动发现 `tests/` 下所有 `test_*.m`,含 `tests/_legacy/`)。
>
> 目录镜像代码三层:`tests/solve` · `tests/simulate` · `tests/reliability`(+ `tests/_legacy` 非核心)。
> 注:本机 **Octave 缺 `datetime`/`optimoptions`/`normxcorr2`** 等 MATLAB 内建 → 个别测试 Octave 下报
> `undefined`(环境差异,非算法 bug);**干净绿在 MATLAB R2020a+**。

## 核心(`code_test()` 默认跑)  ★ = 交付物正确性承重

### `tests/solve/` — 解算核心
| 测试 | 守护的保证 |
|---|---|
| ★ `test_template_center_covariance` | σ_fit = Schur complement 2×2 中心协方差 —— **U 的源头** |
| ★ `test_fit_template_center` | PSF-aware 模板拟合的精度与收敛 |
| ★ `test_per_zpoint` | 单 z N 帧聚合:均值 + 四类 σ + N_eff(AR1) + 3σ trim |
| ★ `test_per_feature_round` | 跨 z WLS 斜率 + u(k) + √max(1,chi2) 外缩放 —— **θ 与 U 的核心** |
| ★ `test_compute_uncertainty` | `u²=sens²u_k²+u_stage²+u_rep²` 的 k=2 RSS 预算 |
| ★ `test_combine_verdict` | ISO 14253 护带判定 `θ+U≤spec` |
| ★ `test_e2e_theta_recovery` | 端到端:注入已知 θ → 链路反算落在 U 内 + 超标判 FAIL |
| `test_compute_sigma_used` | `σ_used=max(κσ_fit, floors)` 保守合成 |
| `test_global_synth` | 跨 round 聚合 + worst-feature θ 选取 |
| `test_compute_psf_sigma` | PSF σ(几何离焦 ⊕ Airy,偶对称)公式 |
| `test_validate_cfg` / `test_validate_pipeline_config` | cfg 完整性 / 模式开关二次校验 |
| `test_solve_standalone` | solve/ 不引用 simulate\|reliability(**可独立打包守护**) |

### `tests/simulate/`
| 测试 | 守护的保证 |
|---|---|
| ★ `test_run_pattern_template_shadow` | estimator_mode 切换下 legacy 主结果 **bit-exact 不变** |
| `test_pattern_z_acceptance` | pattern×z 验收门的分类规则(Pass / LowWeight / Reject) |

### `tests/reliability/`
| 测试 | 守护的保证 |
|---|---|
| ★ `test_validate_nominal_deliverable` | `κ_θ_real=std(θ̂)/mean(U)≤1`:交付物 U(θ) **诚实性**口径 |
| `test_mc_harness_smoke` | MC harness 产 records(字段 schema / 确定性 / error 路径) |
| `test_precision_metrics` | 分层精度提取(L1 单帧 / L2 单 Z)的公式 |

### `tests/`(顶层)
| 测试 | 守护的保证 |
|---|---|
| `test_no_inv_usage` | 全仓静态守护:禁 `inv()`(扫 solve/simulate/reliability/demos/tests) |

## 非核心(仅 `run_all_tests()` 跑)— `tests/_legacy/`
legacy 边缘法部件(`fit_concentric` / `fit_crosshair` / `extract_radial_edges` / `fit_background_plane` /
`huber_irls`)、模板子部件(`ncc_initial_center` / `template_rendering`)、truth-glue(`frame_alias_truth` /
`zres_fres_truth`)、报告序列化(`summary_json` / `chinese_report`)、图像级 smoke(`run_pattern_telecentricity`)。
保护稳定的旧部件/输出格式;**其净结果已被核心 `test_e2e_theta_recovery` 与 shadow 测试覆盖**。

## 缺口与约定(非单元测试,补充覆盖)
- **真图像→θ 的交互验证**:`demos/run_end_to_end_demo`(看图,非断言)。
- **重负载 MC 验收**(数千次真实 fit):`reliability/run_nominal_validation('small'|'full')`,MATLAB+parfor。
- **准确度(增益/bias)**:`reliability/run_precision_scan('theta', ...)`,非单测(重负载,走真实 simulate→fit)。
