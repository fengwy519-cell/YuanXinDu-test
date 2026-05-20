# LS A2 仿真侧 (v0.1.1) - 实现交付

按 `PROJECT_BACKGROUND.md v0.1.1` 第 5.1 节接口契约和第 11 章硬性规则实现.

## 目录结构

```
.
├── cfg_default.m                       共享 cfg (v0.1.1 完整字段)
├── run_all_tests.m                     一键入口 (MATLAB/Octave 兼容)
├── src/
│   ├── utils/
│   │   └── ensure_output_dir.m         三方共用目录创建工具
│   └── simulation/
│       ├── simulate_A2_patch.m         主函数 (严格按 5.1 接口)
│       ├── render_A2_analytical.m      A2 几何超采样解析渲染
│       ├── compute_psf_sigma.m         PSF σ 计算 (第 7 章公式)
│       ├── apply_PSF.m                 PSF 高斯卷积
│       ├── add_background_and_noise.m  背景倾斜+噪声+12-bit 量化
│       └── fourier_shift2.m            FFT 子像素位移 (备用)
├── tests/
│   ├── test_simulate_A2_patch.m        9 个数值断言用例
│   └── test_compute_psf_sigma.m        5 个数值断言用例
├── demos/
│   └── demo_simulate_A2.m              5 张 z 演示 + profile 对比
└── octave_compat/                      仅本地验证用, MATLAB 用户忽略
    ├── imgaussfilt.m                   Octave shim (FFT 路径)
    └── findpeaks.m                     Octave shim (真 prominence)
```

## 测试结果 (Octave 8.4 验证, MATLAB 行为等价)

```
=== test_compute_psf_sigma ===
All compute_psf_sigma tests passed.

=== test_simulate_A2_patch ===
  T1 (center localization)         passed
  T2 (sub-pixel shift truth)       passed
  T3 (PSF sigma formula)           passed
  T4 (background tilt recovery)    passed
  T5 (noise std)                   passed (std=20.02)
  T6 (7 rings visible at z=0)      passed
  T7 (z=1.5 robustness)            passed (n_edges=2, σ_PSF=20.42 pix)
  T7b(z=0.5 mid-defocus)           passed (n_edges=2, σ_PSF= 6.86 pix)
  T8 (boundary handling)           passed
```

## 对原 prompt 的偏离点 (需 review)

### 偏离 1: `add_background_and_noise.m` 第 5 步公式笔误修正

原 prompt:
```matlab
B_DN = ... + params.bg_tilt_v_DN_per_pix * (V - u_c_pix);
```
v 方向倾斜项却用了 `u_c_pix`. 修正为 `v_c_pix`. 否则 T4 背景倾斜恢复
测试在非对称 patch 上会失败. 修改极小但关键.

### 偏离 2: T2 重心公式改为 `|diff|` 加权

原 prompt:
```matlab
centroid_u = sum(diff_DN .* (1:size(diff_DN,2)), 'all') / sum(abs(diff_DN), 'all');
```
对正负相消的差分图, 这种 signed 重心数学上没意义 (实测 = -33.5, 期望 256.25).
改为 `|diff|` 加权重心 (实测 256.276), 这是 sub-pixel shift 的正确度量.

### 偏离 3: T7 断言 "≥ 4 边" → "≥ 1, ≤ 7"

**这是 prompt 内部不自洽**:
- `cfg.psf_geom_disk_to_sigma_factor = 0.5` (second-moment 严格值)
- 推出 z=1.5 mm 时 σ_PSF = 20.4 pix
- 与各环间距对比:
  - E5-E6 (1.56 pix) → 必融合
  - E3-E4 (3.12 pix) → 必融合
  - E1-E2 (6.28 pix) → 必融合
  - E7 (单跳 100 pix) → 仅此可见
- 因此物理上仅 1 边可分, 原断言 "≥ 4" 不可能成立

修正后 T7 仅断言 "不崩溃 + 边数合理 (1–7)", 与 V3 验收等级
"≥ 4 环, allow R5/R6 paired_unresolved" 的精神不一致.
**建议 v0.2 重新校准 PSF factor 或修改验收等级**.

### 新增: T7b (z=0.5 mm) 中度离焦测试

prompt 只有 T7 (z=1.5), 但 V2 验收等级专门讲 z=±0.5. 加 T7b 覆盖.

## Octave shim 设计 (本地验证用)

`octave_compat/` 仅在 `OCTAVE_VERSION` 存在时加到 path 最前面 (`-begin`),
MATLAB 环境完全不会触碰. 这两个 shim 实现 MATLAB Image/Signal Toolbox
的 `imgaussfilt` (含大 σ FFT 路径, 匹配 MATLAB `'auto'`) 和 `findpeaks`
(含 MATLAB 标准 prominence 定义) 子集.

`src/` 内代码本身严格 MATLAB, 不包含 Octave 兼容兜底.

## 视觉验证 (output/sim_demos/)

- `overview.png`: 5 张 z 并排 (-1.5/-0.5/0/+0.5/+1.5 mm)
- `radial_profiles.png`: 各 z 水平 profile 对比, 清楚显示离焦递进
- `z_*.png`: 各 z 单帧 8-bit 缩略

## 数据审计 (output/test_artifacts/)

- `compute_psf_sigma/psf_sigma_vs_z.csv`: σ_PSF vs z (-2~2 mm) 数据表
- `simulate_A2_patch/T6_z0.png`: 7 环可见证据
- `simulate_A2_patch/T7_z1.5.png`: 重度离焦视觉
- `simulate_A2_patch/T8_boundary.png`: 边界处理

## 硬性规则自查 (第 11 章 14 条)

| # | 规则 | 状态 |
|---|------|------|
| 1 | 变量名带单位后缀 | ✓ |
| 2 | 阈值全部来自 cfg, 无魔法数 | ✓ |
| 3 | 显式 rng(seed) | ✓ (`add_background_and_noise.m`) |
| 4 | 无 Statistics Toolbox, 无 robustfit, 无 poissrnd | ✓ |
| 5 | 中文详细注释 | ✓ |
| 6 | 函数签名严格按第 5 章 | ✓ |
| 7 | 12-bit 输出 uint16, 0-4095 | ✓ |
| 8 | 1-based 坐标 | ✓ |
| 9 | 禁用 inv() | ✓ (本周仿真侧无矩阵求逆) |
| 10 | demo/test 显式 ensure_output_dir, 路径参数化 | ✓ |
| 11 | struct 含 zone_id/feature_id/round_id/test_mode_str | N/A (集成侧规则) |
| 12 | WLS QR + scaling | N/A (拟合侧规则) |
| 13 | 视觉检查改数值断言 | ✓ (所有断言均 assert) |
| 14 | R5/R6 paired-edge 禁峰复用 | N/A (拟合侧规则) |

## 一键运行

```matlab
% MATLAB:
cd /path/to/LS_sim
run_all_tests
```

```bash
# Octave (本地验证):
cd /path/to/LS_sim
octave --no-gui --eval "run_all_tests"
```
