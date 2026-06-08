# 架构 · 工作流 · 开发 (ARCHITECTURE)

> 远心度测量工具集的 **算法框架 + 三层工作流(图解)+ 开发参考(数据契约/硬规则/流程)**。
> 上半部(图速览 + §0–§6)Mermaid/PNG 图在 GitHub 与 Claude Code web/app 自动渲染;
> 下半部(§7–§12)是开发参考。配套 [PROJECT_SPEC.md](./PROJECT_SPEC.md)(是什么/为什么/计量框架)、
> [ERROR_LOG.md](./ERROR_LOG.md)(审计/弯路)。历史设计/路线图见 [docs/archive/](./docs/archive/)。

---

## 图速览(PNG 版,便携 / 贴汇报)

**算法框架**
![算法框架](results/figs/arch_algo.png)

**三层架构**
![三层架构](results/figs/arch_layers.png)

**端到端工作流**
![端到端工作流](results/figs/arch_workflow.png)

> PNG 由 `python3 reliability/viz/arch_figs.py` 生成(中文标注,与 report_figs 同字体栈)。
> 下方 **Mermaid** 为可编辑源版(GitHub / Claude Code web 自动渲染),内容与 PNG 一致但更细。

---

## 0. 算法框架 — 远心度测量原理(一句话）

远心镜筒若不完美,主光线带倾角 **θ**;**离焦 z 时像点质心随之线性横移**。扫 z、逐 z 测质心、拟合斜率,即得 θ。

```mermaid
flowchart LR
    A["双远心镜筒<br>主光线残余倾角 θ"] --> B["离焦 z → 质心横移<br>Δc(z) = M·θ·z / p  (object 侧)"]
    B --> C["扫多个 z (±1.5mm, 7点)<br>每 z 拟合质心 c(z)"]
    C --> D["WLS 拟合斜率<br>k = dc/dz  (偶对称 → bias 抵消)"]
    D --> E["θ̂ = sens · k<br>sens = p/M = −2.5 µm/pix"]
    E --> F{"ISO 14253 护带<br>θ̂ + U ≤ 0.20 mrad ?"}
    F -->|是| G["PASS (远心达标)"]
    F -->|否| H["FAIL"]
    style F fill:#fff3cd
    style G fill:#d4edda
```

**两套质心估计器**:`legacy` 边缘法(默认,gain≈1,**当前唯一可放行**)/ `template` PSF 模板法(救小特征,
但亚像素 pixel-locking,**当前不放行**;coarse→fine 候选修复已接入、全链路待复核,见 §4)。

---

## 1. 三层架构与依赖方向

`solve/` 在最底层、**不向外依赖**(可整体打包);`simulate/` 依赖 `solve/`;`reliability/` 依赖二者。

```mermaid
flowchart TB
    subgraph REL["reliability/ — 可信度 (依赖 solve + simulate)"]
        MC["mc/ · nominal MC + validate_nominal_deliverable + σ_model 探针"]
        PRB["probes/ · pixel_locking / aa / phase / bootstrap"]
        SCN["run_precision_scan · compare · repeat · run_*_suite · run_nominal_validation"]
    end
    subgraph SIM["simulate/ — 仿真 (依赖 solve)"]
        CORE["core/ · simulate_feature_patch (render+PSF+噪声+量化)"]
        DRV["drivers/ · run_pattern_telecentricity (流水线编排)"]
        GLUE["glue/ · truth/alias 注入 + template-shadow 估计器切换"]
        RPT["report/ · viz/ · octave_compat/"]
    end
    subgraph SOL["solve/ — ★ 解算核心 (不向外依赖, 可独立打包)"]
        CFG["config/ · geometry/ — cfg_default / build_feature_spec / compute_psf_sigma"]
        SF["single_frame/ — legacy 边缘法 + PSF 模板法 (23 函数)"]
        TEL["per_z/ · telecentricity/ — per_zpoint → per_feature_round(WLS) → U合成 → 护带判定"]
    end
    REL ==> SIM ==> SOL
    style SOL fill:#e8f4e8,stroke:#55a868
    style SIM fill:#eef2fb,stroke:#4c72b0
    style REL fill:#fbeeee,stroke:#c44e52
```

---

## 2. 解算工作流(solve 交付链)

一帧图 → 单帧质心 → 单 z 聚合 → WLS 斜率(θ)→ 不确定度 → 合成 → 护带判定。

```mermaid
flowchart TB
    P["patch.I_DN<br>(单帧仿真/实测灰度图)"] --> FIT{"fit_feature_center<br>cfg.estimator_mode 分支"}
    FIT -->|"legacy (默认, bit-exact)"| L["fit_concentric_center /<br>fit_crosshair_center<br>边缘法 (extract_radial_edges + R7)"]
    FIT -->|"template_primary (白名单)"| T["fit_template_center<br>PSF 模板 varpro (见 §4)"]
    L --> FR1["fr: u_c_pix / σ_center / qc"]
    T --> FR1
    FR1 --> ZP["per_zpoint<br>N 帧 → 单 z 均值中心<br>σ_repeat (跨帧) + σ_fit (自报)"]
    ZP --> PFR["per_feature_round<br>WLS: 质心 c vs z 拟合斜率<br>→ θ_x_raw / θ_y_raw (+ σ_k)"]
    PFR --> URAW["compute_uncertainty_raw<br>U_raw = κ·k·√(σ²/Szz) (GUM, k=2)"]
    URAW --> GS["global_synth<br>多 round/zone 合成 budget"]
    GS --> VRD["combine_object_image_verdict<br>护带 θ̂+U≤spec → Pass/Fail"]
    style FIT fill:#fff3cd
    style PFR fill:#e8f4e8
    style VRD fill:#d4edda
```

---

## 3. 仿真工作流(simulate)

`run_pattern_telecentricity` 编排 `round × z × frame` 三重循环;每帧 `simulate_feature_patch`
按"超采样渲染 → PSF → 下采样 → 噪声/量化"生成图,再喂给解算链。

```mermaid
flowchart TB
    START["run_pattern_telecentricity<br>truth.θ 注入 → 逐 z 真中心 u_true(z)"] --> LOOP["for round × z × frame"]
    LOOP --> SP
    subgraph SP["simulate_feature_patch (core)"]
        direction TB
        RC["render_feature_canvas<br>(超采样 ×10 解析渲染 同心圆/十字)"] --> AP["apply_PSF<br>高斯卷积 σ=σ_psf(z)"]
        AP --> DSb["10×10 box-average 下采样"] --> BN["add_background_and_noise<br>bg + 噪声(rng(seed)确定) + 12bit 量化"]
    end
    SP --> FFC["fit_feature_center<br>(解算链入口, §2)"]
    FFC --> ALIAS["attach_truth_snapshot<br>+ add_fit/qc_alias_fields<br>(注入真值 + err_* 派生)"]
    ALIAS --> SHAD["attach_template_shadow_fit<br>legacy=no-op / shadow=挂诊断 / primary=替换主结果"]
    SHAD --> AGG["per_zpoint → per_feature_round → global_synth"]
    AGG --> RES["res: θ̂ / σ_θ / U / verdict<br>+ 中文报告 + summary.json"]
    style SP fill:#eef2fb
    style SHAD fill:#fff3cd
```

---

## 4. 模板估计器内部(varpro + 抗 pixel-locking 修复)

外层只对中心 (u_c, v_c) 做非线性优化,线性 nuisance `[b0,bu,bv,a]` 在内层 QR 投影(variable
projection,禁 `inv()`)。**2026-06 候选修复(已接入代码,全链路待复核)**:初值从 patch 整数中心改播种到
**legacy 质心**(coarse→fine),针对亚像素 pixel-locking;隔离验证有效,但**全链路 θ-恢复未闭环,A3 暂不放行**(机理详解见 [docs/pixel_locking_fix.md](./docs/pixel_locking_fix.md);复核用 `reliability/run_template_fix_review.m`;另见 SIMULATION_RESULTS §2.3/2.4)。

```mermaid
flowchart TB
    I["观测 patch + 初值 + z"] --> SEED{"cfg.template_seed_from_legacy<br>且 legacy qc ok ?"}
    SEED -->|"是 (修复路径)"| S1["初值 = legacy 质心 (亚像素, gain≈1)<br>跳过 NCC (不重定位回整数栅格)"]
    SEED -->|"否 / legacy 失败"| S2["初值 = patch 中心 (整数)<br>NCC 粗定位 (normxcorr2)"]
    S1 --> OUTER
    S2 --> OUTER
    subgraph OUTER["外层优化 (u_c, v_c) — LM / lsqnonlin"]
        OBJ["template_objective_center_only<br>render_template_patch (aa) → 残差"] --> VP["内层 varpro<br>solve_linear_nuisance_qr (QR, 静默秩亏警告)"]
        VP --> STEP["LM 步 (stall@极小 → 收敛, ever_accepted)"]
        STEP --> OBJ
    end
    OUTER --> COV["template_center_covariance<br>2×2 Σ (Schur 补 + QR)"]
    COV --> SU["compute_sigma_used<br>max(κ·σ_fit, σ_mc, σ_model, σ_floor)"]
    SU --> OUTr["u_fit / σ_used / success<br>→ 回 attach_template_shadow_fit"]
    style SEED fill:#fff3cd
    style S1 fill:#d4edda
```

---

## 5. 可信度验证工作流(reliability)

三条腿:**nominal MC** 证 U 诚实(θ=0)、**精度扫描** 给三级精度、**机理探针** 定位失效本质;
成套脚本一键跑全。结论汇入能力总表。

```mermaid
flowchart TB
    subgraph NOM["① nominal 验证 (U 诚实性, θ=0)"]
        N1["run_nominal_validation"] --> N2["run_nominal_mc_matrix<br>build_mc_jobs → run_single_mc_fit (×4500)"]
        N2 --> N3["validate_nominal_deliverable<br>κ_θ_real = std(θ̂)/mean(U) < 1 ?"]
    end
    subgraph PREC["② 精度表征 (3 级精度)"]
        P1["run_precision_scan<br>mode: z|pattern|nframe|noise|theta"] --> P2["σ_frame(px) · σ_zmean(px) · σ_θ/U/bias(mrad)"]
        P3["run_precision_compare / repeat<br>(legacy vs 模板 / 多 seed 误差棒)"]
    end
    subgraph PRB["③ 机理探针 (定位失效本质)"]
        B1["probe_template_pixel_locking<br>H1/H2 判别 · 增益 vs 位移曲线"]
        B2["probe_template_aa · phase_systematic<br>bootstrap_sigma · run_sigma_model_probe"]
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

## 6. 一图速记:从真值到判定(端到端）

```mermaid
flowchart LR
    TRUTH["truth.θ"] -->|simulate| IMG["仿真图序列<br>(z × frame)"]
    IMG -->|fit| CEN["逐 z 质心 c(z)"]
    CEN -->|WLS| THETA["θ̂ + U"]
    THETA -->|护带| VERD["Pass/Fail"]
    THETA -.->|"对比 truth"| CRED["可信度: bias / κ_θ / 增益<br>(reliability 层闭环验证)"]
    style CRED fill:#fbeeee
    style VERD fill:#d4edda
```

> **当前能力**(2026-06):**当前可信测量路径仍为 legacy A1/A2**(gain≈1,已验证)。模板 A3 的 pixel-locking 机理
> 已定位;coarse→fine 候选修复已接入代码、隔离验证有效,但**全链路 θ-恢复待复核,A3 当前不放行**。A4/B5 待
> legacy-无关初值;B1/B2/B4 失败。

> **两个语义分离(务必牢记)**:① 仿真 **algorithm-QC**(有 truth/error/coverage)vs 实测
> **measurement-verdict**(无 truth),由 `cfg.report_mode` 切;② per-measurement **随机不确定度**
> (Type-A,进 u(θ))vs 跨单元 **系统性**(Type-B,σ_model,单列预算)。

---

# 开发参考(Developer Reference)

> 以下为代码组织 / 数据契约 / 硬规则 / 开发流程(原 ARCHITECTURE_AND_DEV)。代码注释中的
> "见 ARCHITECTURE §9" 等指本节硬规则。

## 7. 关键数据结构契约(字段集必须一致,见硬规则 §9.5)

| struct | 来源 | 关键字段 | 一致性保证 |
|---|---|---|---|
| `frame_result` | 单帧 fit + alias 三件套 | `u_c_pix/v_c_pix`, `sigma_center_u/v_pix`, `qc_pass`, `has_truth`, `u_true_pix`, `err_*`, `algorithm_qc_*` | `add_fit_alias_fields` / `add_algorithm_qc_alias_fields` / `attach_truth_snapshot` |
| `zres` (per z) | `per_zpoint` | `u_mean_pix`, **四类 σ**:`σ_*_mean_{repeat,fit,gate,wls}_pix`, `N_eff_*`, `has_truth`, `err_*_mean`, `qc_pass` | `fill_zres_defaults` 填齐所有 fail 路径 |
| `fres` (per pattern×round) | `per_feature_round` | `k_x/y`, `u_kx/u_ky`(**斜率不确定度**), `chi2_red_*`, `theta_*_raw_mrad`, `U_theta_*_{centroid,wls,model,total_k2}_mrad`, `has_truth`, `theta_*_truth` | `fill_fres_defaults` |
| `record` (MC) | `make_mc_record_template` / `run_single_mc_fit` | `pattern,z_mm,ray_idx,z_idx,frame_idx,seed`, `u_fit/v_fit`, `e_u/v`, `sigma_fit_*`, `sigma_used_*`, `kappa_*`, `success` | 32+字段固定 schema,error 路径也填齐 |
| `verdict`/`per_pattern` (nominal) | `validate_nominal_deliverable` | per-(pattern,axis) `std_theta_mrad/mean_U_mrad/bias_mrad/mean_chi2_red/kappa_real` | 真实链路 κ_θ_real |

> **alias-only**:新增字段只加派生别名,不重命名/删旧字段(`u_c_pix`↔`u_fit_pix`,`sigma_center`↔`sigma_used`)。
> **isfield 兜底**:手工构造的 struct 可能缺新字段,一律 `if isfield(s,'has_truth') && s.has_truth`。

## 8. 核心模块清单(按层)

- **simulation**:`simulate_feature_patch`(入口)· `render_feature_canvas`/`render_concentric_circles`/`render_crosshair` · `compute_psf_sigma`(PSF 物理,偶对称)· `apply_PSF` · `add_background_and_noise` · `build_feature_spec`。
- **fit**:legacy `fit_feature_center`/`fit_concentric_center`/`fit_crosshair_center`/`extract_radial_edges`;template `fit_template_center`(主)/`_A`/`_B` · `solve_linear_nuisance_qr`(varpro)· `template_objective_center_only` · `template_jacobian_center_analytic`/`_fd` · `template_center_covariance`(Schur)· `compute_sigma_used` · `render_template_patch`/`ncc_initial_center`。
- **integration**:`run_pattern_telecentricity`(单pattern驱动)· `per_zpoint` · `per_feature_round`(WLS)· `fit_truth_slope_equal_weight` · `compute_uncertainty_raw`(预算)· `global_synth` · `combine_object_image_verdict` · `attach_template_shadow_fit`(shadow/primary + 抗 locking 播种)· `validate_cfg`/`validate_pipeline_config` · `write_summary_json`/`write_chinese_report`。
- **reliability**:`run_nominal_validation`(harness→records→validate)· `build_mc_jobs`/`run_single_mc_fit`/`run_nominal_mc_matrix` · `validate_nominal_deliverable`(真实链路 κ_θ_real≤1)· `run_precision_scan`/`compare`/`repeat` · `probe_template_pixel_locking` 等探针 · `run_sigma_model_probe`。

## 9. 开发硬规则(违反即错,部分有静态守护)

1. 变量名带单位后缀 `_pix/_um/_mm/_mrad/_DN`。
2. 阈值全走 `cfg`,函数体**禁魔法数**。
3. **禁 `inv()`**(用 `\`/QR/Cholesky)—— `test_no_inv_usage` 扫全项目守护。
4. `cfg.estimator_mode='legacy'` 默认行为 **bit-exact 不变**(`test_run_pattern_template_shadow` 守护)。
5. 新增字段 **alias-only**;struct array **字段集一致**(成功/失败/兜底同字段,`fill_*_defaults` 填齐)。
6. `isfield` 兜底缺字段;显式 `rng(seed)`;12-bit uint16 ∈[0,4095];1-based 坐标。
7. **纯 MATLAB**:不用 Statistics/Signal Toolbox(自实现 / `octave_compat/`);不引 MATLAB/Octave 专有警告 id(用 `warning('off','all')` 便携式)。
8. WLS 顺序:NaN删 → σ floor → w_sqrt → QR → rcond → beta → external scatter scaling。
9. 测试用 `assert`,不许"目视检查";demo/test 首参 `output_dir_base` + `ensure_output_dir`。

## 10. 开发工作流与步骤

1. **读** PROJECT_SPEC(懂交付物链路与计量框架)+ ERROR_LOG(别重蹈)+ 相关源码头注释。
2. **测试先行**:为新逻辑写**合成数据单测**(已知输入→已知输出,`assert`,秒级,不依赖真实 fit)。
3. **改代码**:守 §9 硬规则;legacy 路径 bit-exact;新字段 alias-only + `fill_*_defaults` 同步。
4. **自测**:Octave 跑 `code_test()` 相关子集 + `test_no_inv_usage()`。重负载(MC small/full)交 MATLAB+parfor。
5. **提交**:清晰 commit message;推到指定开发分支;**不**自动建 PR。
6. **更新文档**:SUMMARY_REPORT / IMPROVEMENT_PLAN / 本文相应处。

**分工现实**(本环境 Octave 单线程 512窗 ~30–80s/fit):Octave 做合成单测/smoke/逻辑自检;MATLAB+parfor 做 small/full MC(数千次真实 fit)与重负载探针。**注:legacy fit 依赖 `optimoptions`,Octave 跑不了;模板路径传 `solver='lm'` 可在 Octave 跑(需 `pkg load image`)。**

## 11. 测试体系

- `code_test()`:核心 ~19 项(MATLAB <5min;Octave 部分慢/缺函数)。`run_all_tests()`:全量。
- `test_no_inv_usage()`:禁 inv 静态扫描。
- MC 层快测(合成、秒级):`test_mc_harness_smoke` / `test_validate_nominal_deliverable`(真实链路 κ_θ_real 口径)。
- 重负载验收脚本(**非单测**,MATLAB):`run_nominal_validation('small'|'full')`。
- `tests/_legacy/`:legacy 函数的参考测试(不进 code_test)。`probe/`:一次性诊断脚本。

## 12. 审计后的重构(✅ 已落地,详见 ERROR_LOG §6/§8)

旧 nominal MC 的 coverage/κ/LUT/acceptance 机器(per-frame κ 同义反复、跨相位池化,E1/E2/E10/E13)已**删除**;
nominal 验收改由 `validate_nominal_deliverable` 消费**真实** `per_zpoint`→`per_feature_round` per-phase,核 `κ_θ_real=std(θ̂)/mean(U)≤1`。真实链路跑出 κ_θ_real=0.25–0.68<1 → 交付物 U(θ) 诚实保守。
σ_model 框架(`build_stress_params`/`run_sigma_model_probe`)已就绪,结论"本装置 θ σ_model≈0"见 [IMPROVEMENT_PLAN §σ_model](./IMPROVEMENT_PLAN.md)(原 TASK6,详档归档于 docs/archive/)。
