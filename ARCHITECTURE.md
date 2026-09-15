# 代码架构与开发规范 (ARCHITECTURE)

> **本文讲**：代码怎么分层、数据结构契约是什么、流程怎么走、开发要守哪些硬规则、测试怎么组织。
> 计量口径见 [PROJECT_SPEC.md](./PROJECT_SPEC.md)，操作见 [HOW_TO_USE.md](./HOW_TO_USE.md)。
> 下方 Mermaid 图在 GitHub 与 Claude Code web/app 中自动渲染；PNG 版见 `results/figs/arch_*.png`
> （生成器 `python3 reliability/viz/arch_figs.py`）。

---

## 1. 三层架构与依赖方向

![三层架构](results/figs/arch_layers.png)

```mermaid
flowchart TB
    subgraph REL["reliability/ — 可信度 (依赖 solve + simulate)"]
        MC["mc/ · nominal MC + validate_nominal_deliverable + σ_model 探针"]
        PRB["probes/ · pixel_locking / aa / phase / bootstrap / inverse_crime"]
        SCN["run_precision_scan · compare · repeat · run_*_suite · run_nominal_validation"]
    end
    subgraph SIM["simulate/ — 仿真 (依赖 solve)"]
        CORE["core/ · simulate_feature_patch (render + PSF + 噪声 + 量化)"]
        DRV["drivers/ · run_pattern_telecentricity (流水线编排)"]
        GLUE["glue/ · truth/alias 注入 + 估计器切换"]
        RPT["report/ · viz/ · octave_compat/"]
    end
    subgraph SOL["solve/ — ★ 解算核心 (不向外依赖, 可独立打包)"]
        CFG["config/ · geometry/ — cfg_default / build_feature_spec / compute_psf_sigma"]
        SF["single_frame/ — legacy 边缘法 + PSF 模板法"]
        TEL["per_z/ · telecentricity/ — per_zpoint → per_feature_round(WLS) → U 合成 → 护带判定"]
    end
    REL ==> SIM ==> SOL
    style SOL fill:#e8f4e8,stroke:#55a868
    style SIM fill:#eef2fb,stroke:#4c72b0
    style REL fill:#fbeeee,stroke:#c44e52
```

依赖单向：`reliability/` → `simulate/` → `solve/`。`solve/` 经依赖闭包校验不引用任何外部文件，
可整体拷出作为独立解算工具（由 `test_solve_standalone` 守护）。

### 数据流总览

```
solve/config/cfg_default.m  ── 所有阈值的唯一来源 (函数体禁魔法数)
        │
        ▼
simulate/core/       渲染(oversample=10) → PSF(高斯) → 降采样 → 背景+噪声 → 12-bit
        │  patch.I_DN (uint16)
        ▼
solve/single_frame/  单帧 → 质心 + 单帧协方差 σ_fit
        │  legacy:   fit_feature_center → fit_concentric_center / fit_crosshair_center
        │  template: fit_template_center (varpro + QR + LM) + template_center_covariance
        ▼  frame_result
solve/per_z/ + solve/telecentricity/
        │  per_zpoint (单 z N 帧聚合) → per_feature_round (跨 z WLS → θ ± u)
        │  → compute_uncertainty_raw (k=2 预算) → global_synth → combine_object_image_verdict
        ▼  res.verdict + summary.json + report_ch.md
reliability/mc/      MC harness 批量 records → validate_nominal_deliverable
                     (跑真实 per_zpoint → per_feature_round per-phase, 核 κ_θ_real ≤ 1)
```

**两个语义分离**（务必牢记）：

- **仿真 algorithm-QC**（有 truth / error / coverage）vs **实测 measurement-verdict**（无 truth）
  —— 由 `cfg.report_mode` 切换。
- **per-measurement 随机不确定度**（Type A，进 u(θ)）vs **跨单元系统性**（Type B，σ_model，单列预算）。

---

## 2. 解算工作流（`solve/` 交付链）

一帧图 → 单帧质心 → 单 z 聚合 → WLS 斜率（θ）→ 不确定度 → 合成 → 护带判定。

```mermaid
flowchart TB
    P["patch.I_DN<br>(单帧仿真/实测灰度图)"] --> FIT{"fit_feature_center<br>cfg.estimator_mode 分支"}
    FIT -->|"legacy (默认, bit-exact)"| L["fit_concentric_center /<br>fit_crosshair_center<br>边缘法 (extract_radial_edges + R7)"]
    FIT -->|"template_primary (白名单)"| T["fit_template_center<br>PSF 模板 varpro (见 §4)"]
    L --> FR1["fr: u_c_pix / σ_center / qc"]
    T --> FR1
    FR1 --> ZP["per_zpoint<br>N 帧 → 单 z 均值中心<br>σ_repeat (跨帧) + σ_fit (自报) + N_eff"]
    ZP --> PFR["per_feature_round<br>WLS: 质心 c vs z 拟合斜率<br>→ θ_x_raw / θ_y_raw (+ u_k)"]
    PFR --> URAW["compute_uncertainty_raw<br>RSS 预算 → U_k2 = 2√u²(θ)"]
    URAW --> GS["global_synth<br>多 round/zone 合成"]
    GS --> VRD["combine_object_image_verdict<br>护带 θ̂ + U ≤ spec → Pass/Fail"]
    style FIT fill:#fff3cd
    style PFR fill:#e8f4e8
    style VRD fill:#d4edda
```

---

## 3. 仿真工作流（`simulate/`）

![端到端工作流](results/figs/arch_workflow.png)

```mermaid
flowchart TB
    START["run_pattern_telecentricity<br>truth.θ 注入 → 逐 z 真中心 u_true(z)"] --> LOOP["for round × z × frame"]
    LOOP --> SP
    subgraph SP["simulate_feature_patch (core)"]
        direction TB
        RC["render_feature_canvas<br>(超采样 ×10 解析渲染 同心圆/十字)"] --> AP["apply_PSF<br>高斯卷积 σ = σ_psf(z)"]
        AP --> DSb["10×10 box-average 下采样"] --> BN["add_background_and_noise<br>bg + 噪声(rng(seed) 确定) + 12-bit 量化"]
    end
    SP --> FFC["fit_feature_center<br>(解算链入口, §2)"]
    FFC --> ALIAS["attach_truth_snapshot<br>+ add_fit/qc_alias_fields<br>(注入真值 + err_* 派生)"]
    ALIAS --> SHAD["attach_template_shadow_fit<br>legacy = no-op / shadow = 挂诊断 / primary = 替换主结果"]
    SHAD --> AGG["per_zpoint → per_feature_round → global_synth"]
    AGG --> RES["res: θ̂ / σ_θ / U / verdict<br>+ 中文报告 + summary.json"]
    style SP fill:#eef2fb
    style SHAD fill:#fff3cd
```

---

## 4. 模板估计器内部（VarPro + coarse→fine 初值）

外层只对中心 `(u_c, v_c)` 做非线性优化；线性 nuisance `[b0, bu, bv, a]` 在内层由 QR 投影消去
（variable projection，禁 `inv()`）。初值由 legacy 质心播种（coarse→fine），使优化从一个已在
亚像素真极小附近的位置出发。

```mermaid
flowchart TB
    I["观测 patch + 初值 + z"] --> SEED{"cfg.template_seed_from_legacy<br>且 legacy qc ok ?"}
    SEED -->|是| S1["初值 = legacy 质心 (亚像素)<br>跳过 NCC (不重定位回整数栅格)"]
    SEED -->|"否 / legacy 失败"| S2["初值 = patch 中心 (整数)<br>NCC 粗定位 (normxcorr2)"]
    S1 --> OUTER
    S2 --> OUTER
    subgraph OUTER["外层优化 (u_c, v_c) — LM / lsqnonlin"]
        OBJ["template_objective_center_only<br>render_template_patch (aa) → 残差"] --> VP["内层 varpro<br>solve_linear_nuisance_qr (QR)"]
        VP --> STEP["LM 步 (ever_accepted 区分收敛与迈不动)"]
        STEP --> OBJ
    end
    OUTER --> COV["template_center_covariance<br>2×2 Σ (Schur 补 + QR)"]
    COV --> SU["compute_sigma_used<br>max(κ·σ_fit, σ_mc, σ_model, σ_floor)"]
    SU --> OUTr["u_fit / σ_used / success<br>→ 回 attach_template_shadow_fit"]
    style SEED fill:#fff3cd
    style S1 fill:#d4edda
```

`attach_template_shadow_fit` 的三种行为：

| `cfg.estimator_mode` | 行为 |
|---|---|
| `'legacy'`（默认） | no-op，零开销，legacy 路径完全 dormant |
| `'template_shadow'` | 调模板拟合并挂 `fr.diagnostics.template` 作诊断，**不替换**任何顶层字段 |
| `'template_primary'` | pattern 命中 `cfg.template_primary_patterns` 白名单、模板成功、σ 有限时，
替换 `u_c_pix` / `v_c_pix` / `sigma_center_*_pix` / `qc_pass` / `qc_reason` 六个字段，
并重跑 alias 使派生字段同步；否则行为同 shadow |

替换是 **pattern-level 决定**：同一 run 内所有帧要么全替换、要么全不替换，保证 struct array 字段集一致。

---

## 5. 可信度验证工作流（`reliability/`）

```mermaid
flowchart TB
    subgraph NOM["① nominal 验证 (U 诚实性, θ=0)"]
        N1["run_nominal_validation"] --> N2["run_nominal_mc_matrix<br>build_mc_jobs → run_single_mc_fit"]
        N2 --> N3["validate_nominal_deliverable<br>κ_θ_real = std(θ̂)/mean(U) ≤ 1 ?"]
    end
    subgraph PREC["② 精度表征 (三级精度)"]
        P1["run_precision_scan<br>mode: z | pattern | nframe | noise | theta"] --> P2["σ_frame(px) · σ_zmean(px) · σ_θ/U/bias(mrad)"]
        P3["run_precision_compare / repeat<br>(两估计器并排 / 多 seed 误差棒)"]
    end
    subgraph PRB["③ 机理探针 (定位失效本质)"]
        B1["probe_template_pixel_locking<br>增益 vs 位移曲线"]
        B2["probe_template_aa · probe_phase_systematic<br>probe_bootstrap_sigma · run_sigma_model_probe"]
    end
    subgraph SUITE["④ 成套实验 (一键)"]
        S1["run_characterization_suite<br>run_sim_gap_suite · run_zero_telecentric_bias_sweep"]
    end
    NOM --> OUT["可信度结论<br>U 诚实 ✓ + 估计器无偏 ✓ + 能力总表"]
    PREC --> OUT
    PRB --> OUT
    SUITE --> OUT
    style OUT fill:#d4edda,stroke:#55a868
    style PRB fill:#fbeeee
```

---

## 6. 数据结构契约

**字段集必须一致**（见 §7 硬规则 5）。任何拟合分支（成功 / 失败 / 兜底）返回同一字段集，
由 `fill_*_defaults` 填齐。

| struct | 来源 | 关键字段 | 一致性保证 |
|---|---|---|---|
| `frame_result` | 单帧 fit + alias 三件套 | `u_c_pix`/`v_c_pix`、`sigma_center_u/v_pix`、`qc_pass`、`has_truth`、`u_true_pix`、`err_*`、`algorithm_qc_*` | `add_fit_alias_fields` / `add_algorithm_qc_alias_fields` / `attach_truth_snapshot` |
| `zres`（per z） | `per_zpoint` | `u_mean_pix`、四类 σ `sigma_*_mean_{repeat,fit,gate,wls}_pix`、`N_eff_*`、`has_truth`、`err_*_mean`、`qc_pass` | `fill_zres_defaults` |
| `fres`（per pattern × round） | `per_feature_round` | `k_x`/`k_y`、`u_kx`/`u_ky`（斜率不确定度）、`chi2_red_*`、`theta_*_raw_mrad`、`U_theta_*_{centroid,wls,model,total_k2}_mrad`、`has_truth`、`theta_*_truth` | `fill_fres_defaults` |
| `record`（MC） | `make_mc_record_template` / `run_single_mc_fit` | `pattern`/`z_mm`/`ray_idx`/`z_idx`/`frame_idx`/`seed`、`u_fit`/`v_fit`、`e_u`/`e_v`、`sigma_fit_*`、`sigma_used_*`、`kappa_*`、`success` | 32+ 字段固定 schema，error 路径也填齐 |
| `verdict` / `per_pattern` | `validate_nominal_deliverable` | per-(pattern, axis) `std_theta_mrad` / `mean_U_mrad` / `bias_mrad` / `mean_chi2_red` / `kappa_real` | 真实链路产出 |

- **alias-only**：新增字段只加派生别名，不重命名 / 删除旧字段（`u_c_pix` ↔ `u_fit_pix`，
  `sigma_center` ↔ `sigma_used`）。
- **isfield 兜底**：手工构造的 struct 可能缺新字段，一律 `if isfield(s,'has_truth') && s.has_truth`。

---

## 7. 开发硬规则（违反即错，部分有静态守护）

1. 变量名带单位后缀 `_pix` / `_um` / `_mm` / `_mrad` / `_DN`。
2. 阈值全部走 `cfg`，函数体内**禁魔法数**。
3. **禁 `inv()`** —— 用 `\` / QR / Cholesky。`test_no_inv_usage` 扫 `solve/ simulate/ reliability/ demos/ tests/` 守护。
4. `cfg.estimator_mode = 'legacy'` 的默认行为 **bit-exact 不变**（`test_run_pattern_template_shadow` 守护）。
   所有新功能由 cfg 开关控制，默认值下数值结果逐位一致。
5. 新增字段 **alias-only**；struct array **字段集一致**（成功 / 失败 / 兜底同字段）。
6. `isfield` 兜底缺字段；显式 `rng(seed)`；12-bit `uint16 ∈ [0, 4095]`；1-based 坐标。
7. 不依赖 Statistics / Signal Toolbox（自实现或走 `simulate/octave_compat/`）。
8. WLS 固定顺序：NaN 删 → σ floor → w_sqrt → QR → rcond → beta → external scatter scaling。
9. 测试用 `assert`，不允许"目视检查"；demo / test 首参 `output_dir_base` + `ensure_output_dir`。

---

## 8. 核心模块清单

**simulate**：`simulate_feature_patch`（入口）· `render_feature_canvas` / `render_concentric_circles` /
`render_crosshair` · `apply_PSF` · `add_background_and_noise`（亮度 / DN / 噪声 / 量化）·
`build_stress_params`（stress 旋钮，默认全 0 → bit-exact）· `run_pattern_telecentricity`（驱动）·
`lookup_pattern_z_acceptance`（pattern × z 验收门）· `write_summary_json` / `write_chinese_report`。

**solve/geometry**：`build_feature_spec` · `compute_psf_sigma`（PSF 物理，偶对称）· `compute_feature_window_pix`。

**solve/single_frame**：
legacy —— `fit_feature_center` / `fit_concentric_center` / `fit_crosshair_center` /
`extract_radial_edges` / `extract_1d_edges` / `extract_R7_edges_relaxed` / `fit_R7_only` /
`fit_background_plane` / `huber_irls`；
template —— `fit_template_center`（主）/ `fit_template_center_A` · `render_template_patch` ·
`apply_psf_to_template` · `build_psf_kernel_gaussian` · `ncc_initial_center` ·
`template_objective_center_only` · `template_jacobian_center_analytic` / `_fd` ·
`solve_linear_nuisance_qr`（varpro）· `template_center_covariance`（Schur）· `compute_sigma_used` ·
`lookup_template_uncertainty_lut`。

**solve/per_z + telecentricity**：`per_zpoint` · `per_feature_round`（内含 `wls_qr_fit`）·
`fit_truth_slope_equal_weight` · `compute_uncertainty_raw` · `global_synth` ·
`combine_object_image_verdict`。

**reliability/mc**：harness —— `get_mc_preset` · `build_mc_jobs`（pattern → noise → ray(phase) → z → frame）·
`make_mc_record_template` · `run_single_mc_fit` · `run_nominal_mc_matrix`；
验证 —— `validate_nominal_deliverable`（消费真实 `per_zpoint` → `per_feature_round` per-phase，
核 `κ_θ_real = std(θ̂)/mean(交付物 U_kx) ≤ 1`）· `run_sigma_model_probe`。

---

## 9. 测试体系

| 入口 | 范围 |
|---|---|
| `code_test()` | **核心回归 19 项**（承重测试 ★ + 基础守护 + 端到端 / 独立性）。日常开发跑这个，MATLAB < 5 min |
| `run_all_tests()` | 全量（自动发现 `tests/` 下所有 `test_*.m`，含 `tests/_legacy/`） |
| `test_no_inv_usage()` | 全仓静态检查：禁 `inv()` |
| `run_nominal_validation('small'\|'full')` | **重负载验收脚本**（非单测）：数千次真实 fit，MATLAB + parfor |

测试目录镜像代码三层：`tests/solve` · `tests/simulate` · `tests/reliability`（+ `tests/_legacy` 非核心）。
每个测试守护什么保证，见 [tests/README.md](./tests/README.md)。

**分工现实**：Octave 单线程下单次 512 窗模板拟合约 30–80 s，故合成单测 / smoke / 逻辑自检在 Octave 跑，
数千次真实 fit 的 MC 与重负载探针在 MATLAB + parfor 跑。Octave 缺 `datetime` / `optimoptions` /
`normxcorr2` 等 MATLAB 内建，个别测试在 Octave 下报 `undefined` 属环境差异；干净绿在 MATLAB R2020a+。

---

## 10. 开发工作流（加功能 / 改算法）

1. **读** [PROJECT_SPEC.md](./PROJECT_SPEC.md)（交付物链路与验证框架）+
   [docs/ENGINEERING_LESSONS.md](./docs/ENGINEERING_LESSONS.md)（可复用经验与已知待办）+ 相关源码头注释。
2. **测试先行**：为新逻辑写**合成数据单测**（已知输入 → 已知输出，`assert`，秒级，不依赖真实 fit）。
   重负载真实 fit 的验证放 MATLAB（§9）。
3. **改代码**：守 §7 硬规则；legacy 路径 bit-exact；新字段 alias-only + `fill_*_defaults` 同步。
4. **自测**：跑 `code_test()` 相关子集 + `test_no_inv_usage()`。
5. **提交**：清晰的 commit message；推到指定开发分支。
6. **同步文档**：结论变化同步到 README §4/§7 与 `results/SIMULATION_RESULTS.md`；
   接口变化同步到本文 §6/§8 与 [HOW_TO_USE.md](./HOW_TO_USE.md)。
