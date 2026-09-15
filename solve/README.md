# solve/ — 远心度解算核心(可独立打包)

**输入图像 → 输出 θ ± U → 判定。** 本文件夹不依赖 `simulate/` 或 `reliability/`,
可整体拷出当作独立解算工具用(已用依赖闭包校验:`solve/` 不引用外部任何文件)。

## 目录
| 子目录 | 职责 |
|---|---|
| `config/` | `cfg_default`(唯一阈值来源)+ `validate_cfg` / `validate_pipeline_config` |
| `geometry/` | 靶标几何 `build_feature_spec`、PSF 物理 `compute_psf_sigma`、ROI 窗口 `compute_feature_window_pix` |
| `single_frame/` | **单帧质心拟合**。legacy 边缘法 `fit_concentric_center`/`fit_crosshair_center`(经 `fit_feature_center` 分派);PSF-aware 模板法 `fit_template_center` + varpro/Schur 协方差/手写 LM 全套 |
| `per_z/` | **单 Z 聚合** `per_zpoint`(N 帧 → 均值中心 ± 四类 σ + N_eff) |
| `telecentricity/` | **远心度计算** `per_feature_round`(跨 z WLS 斜率)→ `compute_uncertainty_raw`(预算)→ `global_synth` → `combine_object_image_verdict`(ISO 14253 护带) |
| `viz/` | 结果绘图(uz/vz 拟合、残差、预算、σ-vs-z、汇总表) |
| `utils/` | `ensure_output_dir` |

## 链路(计量口径详见仓库根 [PROJECT_SPEC.md](../PROJECT_SPEC.md) §3)
```
图像 ─fit_feature_center / fit_template_center─► (u_c,v_c)±σ_fit
     ─per_zpoint─► u_mean±σ_mean  ─per_feature_round(WLS)─► k±u(k) → θ=sens·k
     ─compute_uncertainty_raw─► U=2·√Σu²  ─combine_object_image_verdict─► θ+U≤spec? PASS
```

## 独立使用(MATLAB R2020a+ / Octave + image,optim 包)
```matlab
addpath(genpath('solve'));
cfg  = cfg_default();
spec = build_feature_spec('A2', cfg);

% 单帧:实测图像 I_DN(亮场+暗特征),初值 (u0,v0),离焦 z(mm)
fr   = fit_feature_center(I_DN, u0, v0, spec, cfg, z);   % 或 fit_template_center(I_DN,spec,u0,v0,z,cfg)

% 每 z 拍 N 帧 → per_zpoint;多 z → per_feature_round → 不确定度 → 判定
zres = per_zpoint(frame_results, cfg);                   % frame_results: N×1 struct array
fres = per_feature_round(zres_array, 'object', cfg);
U    = compute_uncertainty_raw(fres, cfg);
```

## 设计约束(开发硬规则, 详见 [ARCHITECTURE.md §7](../ARCHITECTURE.md))
- **禁 `inv()`**:全部左除 / QR / Cholesky。
- 无强 toolbox 依赖:`lsqnonlin` 缺失时 `fit_template_center` 自动回退手写 LM。
- 变量名带单位后缀(`_pix/_um/_mm/_mrad/_DN`),阈值只来自 `cfg`。

> 真值注入 / alias / 估计器切换的**粘合代码在 `simulate/glue/`**(仅仿真验证需要,实测不用);
> 跨单元系统误差 σ_model 的标定在 `reliability/`。解算核心对二者均无依赖。

> 实测接入时设 `cfg.report_mode='measurement'`(首页只显 Measurement Verdict,无 truth/error);
> 估计器选择与各 pattern 的能力边界见 [README §4/§7](../README.md)。
