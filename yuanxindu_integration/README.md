# LS 远心度测试 - 集成侧交付物 (v0.1.1)

实现 PROJECT_BACKGROUND v0.1.1 集成侧规范: 多帧/多 z/多轮聚合, WLS QR 拟合远心度, 不确定度合成, 端到端验证.

---

## 目录结构

```
ls_telecentricity/
├── cfg/
│   ├── cfg_default.m              所有 cfg 字段 (v0.1.1 §6)
│   └── validate_cfg.m             字段存在性 / 类型 / 范围校验
├── src/
│   ├── utils/
│   │   └── ensure_output_dir.m    显式 mkdir 工具
│   ├── integration/
│   │   ├── per_zpoint.m                  多帧聚合, 输出 4 类 sigma
│   │   ├── per_feature_round.m           WLS QR 拟合 u(z)/v(z) → θ
│   │   ├── compute_uncertainty_raw.m     U_raw_k2 不确定度合成 + budget
│   │   ├── compute_stage_runout_truth.m  stage runout 真值小工具
│   │   ├── global_synth.m                多 round 聚合 + verdict
│   │   └── combine_object_image_verdict.m  object/image 终判定
│   └── viz/
│       ├── plot_uz_vz_fit.m              u(z)/v(z) WLS 拟合图
│       ├── plot_residuals.m              残差 stem 图
│       └── plot_uncertainty_budget.m     不确定度预算柱状图
├── demos/
│   ├── run_end_to_end_demo.m             端到端 θ_x_obj=0.10 mrad 反算
│   ├── run_validation_C0_C1_C4.m         C0/C1/C4 三 case × 3 seed
│   └── demo_z_range_sweep.m              z 扫描表格骨架 (v0.1 数据 NaN)
├── tests/
│   ├── test_validate_cfg.m               13 sub-test
│   ├── test_per_zpoint.m                 8 sub-test
│   ├── test_per_feature_round.m          11 sub-test
│   ├── test_compute_uncertainty.m        7 sub-test
│   ├── test_global_synth.m               8 sub-test
│   ├── test_combine_verdict.m            6 sub-test (含静态三元检查)
│   ├── test_no_inv_usage.m               全项目静态扫描 (硬性规则 §11.9)
│   ├── test_end_to_end_C0.m              依赖仿真/拟合侧, 缺失自动跳过
│   ├── test_end_to_end_C1.m
│   └── test_end_to_end_C4.m
└── run_all_tests.m                       顶层驱动 (10 个测试)
```

---

## 关键设计 (v0.1.1)

### 1. 远心度公式 (§3)
- object-side: `θ_x_mrad = (p_um_per_pix / M_dimless) × k_x_pix_per_mm`
- image-side: `θ_x_mrad = p_um_per_pix × k_x_pix_per_mm`
- 1 μm/mm ≡ 1 mrad

### 2. WLS QR 流程 (§11.12, per_feature_round)

严格顺序: **drop qc → NaN delete → sigma floor → w_sqrt → QR → rcond 检查 → beta = R\\(Q'\\*yw) → chi2_red 外部 scatter scaling**.

`cov_beta = R\\(R'\\I) × max(1, chi2_red)`. 全程**不**使用 `inv()`.

### 3. 四类 sigma (§8, per_zpoint)
| 字段 | 计算 | 用途 |
|---|---|---|
| `sigma_*_mean_repeat_pix` | `std(kept) / √N_eff` | 帧间散布 |
| `sigma_*_mean_fit_pix` | `√mean(σ²_kept) / √N_eff` | 单帧拟合不确定度均值 |
| `sigma_*_mean_gate_pix` | `max(repeat, fit)` | algorithm gate |
| `sigma_*_mean_wls_pix` | 按 `cfg.sigma_mean_combine_str` | WLS 权重 |

### 4. stage runout 真值与不确定度分离 (§3, §6)
- `truth.stage_apparent_*_mrad`: 真实物理效应, 进入 apparent θ_raw, **不扣除** (mode='included_in_apparent')
- `cfg.u_stage_residual_*_mrad`: 标定残差不确定度, 进入 U_raw_k2 预算
- C4 case (test_end_to_end_C4) 专门验证这一分离

### 5. 硬性规则核查
- §11.9 禁 `inv()` → `test_no_inv_usage.m` 静态扫描
- combine_verdict 禁三元 → `test_combine_verdict.m T6` 静态扫描
- 所有 demo/test 显式 `ensure_output_dir`
- 所有 result struct 含 `zone_id_str` / `feature_id` / `round_id` / `test_mode_str`

---

## 运行

集成侧测试 (不依赖外部仿真/拟合侧):

```matlab
cd ls_telecentricity
run_all_tests   % 运行全部 10 个测试
```

依赖外部模块的端到端测试 (C0/C1/C4) 在缺 `simulate_A2_patch` 或 `fit_A2_center` 时**自动跳过**并发 warning, 不报错. 仿真/拟合侧加入 path 后再跑.

端到端 demo:

```matlab
run_end_to_end_demo('output')
```

---

## 本周验收对照 (PROJECT_BACKGROUND §12 集成侧)

| 项 | 实现 |
|---|---|
| cfg 字段完整, validate 缺字段立即 error | ✅ `cfg_default.m` + `validate_cfg.m` |
| per_zpoint 输出 4 类 sigma | ✅ `per_zpoint.m` |
| per_feature_round QR + external scatter scaling | ✅ `per_feature_round.m` wls_qr_fit |
| 端到端 demo θ_x=0.10 mrad 反算 | ✅ `run_end_to_end_demo.m` |
| C0 噪声底 | ✅ `run_validation_C0_C1_C4` + `test_end_to_end_C0` |
| C4 stage runout 不被自动扣 | ✅ `test_end_to_end_C4` |
| z_range_sweep 表字段定义 | ✅ `demo_z_range_sweep.m` |
| 所有 struct 含分组字段 | ✅ `fill_zres_defaults` / `make_*` 辅助 |
| 禁用 inv() | ✅ `test_no_inv_usage.m` |
| 禁用三元 (combine_verdict) | ✅ `test_combine_verdict.m T6` |

---

## 已知 v0.1 限制 (留待 v0.2)

- `demo_z_range_sweep.m` 仅写数据表骨架, 实际填值需仿真/拟合侧接入
- `cfg.sigma_mean_combine_str='max'` 是工程保守策略, 严格不确定度合成 (含相关性) 走 v0.7
- PSF 模型几何项严格 (uniform disk 二阶矩), Airy 项为经验拟合
- `cfg.feature_mask_margin_pix` 固定 60, v0.2 可改 auto_from_edge_width
