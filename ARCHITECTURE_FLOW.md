# 架构与工作流可视化 (ARCHITECTURE_FLOW)

> 远心度测量工具集的 **算法框架** + **解算 / 仿真 / 可信度** 三层工作流程。
> 下方 Mermaid 图在 GitHub 与 Claude Code web/app 中自动渲染(终端里显示为代码)。
> 权威细节见 [solve/README.md](./solve/README.md) · [results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md)。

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

**两套质心估计器**:`legacy` 边缘法(默认,gain≈1 可测)/ `template` PSF 模板法(救小特征,
但亚像素 pixel-locking,已用 coarse→fine 初值修复,见 §4)。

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
projection,禁 `inv()`)。**2026-06 修复**:初值从 patch 整数中心改播种到 **legacy 质心**(coarse→fine),
治亚像素 pixel-locking(详见 SIMULATION_RESULTS §2.3/2.4)。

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

> **当前能力**(2026-06):legacy A1/A2 已验证可测(gain≈1);模板 A3 经 coarse→fine 修复
> (隔离 0.13→0.97,全链路 MATLAB 复核中);A4/B5 待 legacy-无关初值;B1/B2/B4 失败。
