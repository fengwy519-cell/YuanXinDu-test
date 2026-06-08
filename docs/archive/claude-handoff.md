# claude-handoff.md — 当前任务状态交接

> 本文件用于跨会话交接。冻结快照分支 `claude/admiring-cerf-O6n4N`;当前开发分支
> **`claude/template-subpixel-antilock`**(HEAD `c2c2d6d`)。
> 权威结论文档:[results/SIMULATION_RESULTS.md](./results/SIMULATION_RESULTS.md) · [IMPROVEMENT_PLAN.md](./IMPROVEMENT_PLAN.md) · [ERROR_LOG.md](./ERROR_LOG.md)。

---

## 1. 项目一句话
LS 双远心镜筒 **远心度 θ** 的 **仿真 + 反算** 工具集:验证 θ ≤ **0.20 mrad**(规格),
扩展不确定度 U ≤ **0.05 mrad(k=2)**。硬件:M=−1,p=2.5 μm/pix,NA=0.068,λ=0.625 μm,
12-bit,9 种 pattern(A1–A4 同心圆 / B1–B5 十字线)。
原理:远心 ↔ 质心随离焦线性平移。扫 z → 每 z 拟合质心 → WLS 斜率 → θ = sens·k,sens = p/M = −2.5。

## 2. 架构(三层,已重组)
- `solve/`  解算核心(**可独立打包,不向外依赖**;config/geometry/single_frame/per_z/telecentricity/viz/utils)
- `simulate/`  仿真(依赖 solve/;core/drivers/glue/report/viz/octave_compat)
- `reliability/`  可信度(依赖 solve/+simulate/;mc/probes/viz)
- 交付链:`simulate_feature_patch` → `fit_feature_center`/`fit_template_center` →
  `per_zpoint` → `per_feature_round`(WLS) → `compute_uncertainty_raw` →
  `global_synth` → `combine_object_image_verdict`。
- 两套估计器:**legacy** 边缘法(默认 `cfg.estimator_mode='legacy'`,bit-exact)
  与 **PSF-aware 模板法**(`fit_template_center`,varpro+QR+LM;经
  `attach_template_shadow_fit` 在 `template_primary` 模式 + 白名单启用)。

## 3. 当前能力结论(★ 最重要)
**只有 legacy(A1/A2)能测非零远心度;模板法(A3/A4/B5)被 pixel-locking 压成 ≈0,不可测。**

| Pattern | 估计器 | U(θ)@θ=0 | 非零 θ 恢复 | 测量可用? |
|---|---|---|---|---|
| A1 | legacy | 0.034 | 待验(同 A2 族) | 可用(待验) |
| **A2** | **legacy** | **0.025** | **线性 → 0.20 ✓**(0.20→0.205) | **★ 已验证** |
| A3 | 模板 | 0.033 | **0.20→0.008(locking)** | ✗ 低估,不可测 |
| A4 | 模板 | 0.039 | 推定同 A3 | ✗ 低估(待复核) |
| B5 | 模板 | 0.047 | 推定同 A3 | ✗ 低估(待复核) |
| B3 | 模板 | 0.167 | 推定同 A3 | ✗(且 U 大) |
| B1/B2/B4 | — | 失败 | — | ✗ 不可用 |

## 4. ★ 两次翻车的完整经过(防止重蹈)
1. **6-03 早**:从 θ-恢复扫描得"模板测不出非零 θ(pixel-locking,0.20→0.008)"——**正确**。
2. **6-03 中**:误以为(1)是 `run_sim_gap_suite` 不可复现异常,**撤回**改成"模板可测 0.182"——
   **错**。那个 0.182 从未在确认的 `template_primary` 下复现(极可能是 legacy/配置回退)。
3. **6-04(本次)**:**撤销(2)的撤回,恢复(1)**。坐实证据:
   - 用户独立 fresh 跑 `run_precision_scan('theta')` 两次(白名单 `{A3}` 与 `{A2,A3,B5}`)→ 逐行一致 **0.20→0.0078**,与(1)吻合。
   - 我隔离复核(Octave,`fit_template_center('solver','lm')` 直扫亚像素真中心):质心被拉向**整数像素初值**,增益随位移升向 1(**0.12px→0.70,0.30→0.85,0.60→0.85,1.2px→0.93**)→ **pixel-locking 判定性指纹**;NCC 开/关逐位一致 → 是拟合内核,不是坐标 bug;大 θ 能跟 → 排除坐标 bug。
   - **没有 suite bug**:suite 当时的 ≈0 是对的。
4. **教训**:θ=0 处一切正常会掩盖非零 θ 的锁死;**单一异常数(0.182)不能推翻三源一致的结论**;隔离可复现实验 > 复杂 suite 的一次输出。

## 5. 进展 + 待办(Tier 0)
- **✓ pixel-locking 已定位 = H2**(优化器没迈到亚像素真极小,非渲染缺陷):初值放真值 → 两 solver 都 gain≈1;
  lsqnonlin `iter1/exitflag4`;aa 无效。详见 SIMULATION_RESULTS §2.3。
- **✓ 主修法已实现**(commit `5ae4200`):coarse→fine —— 模板初值播种到 legacy 质心 + 跳 NCC + `template_solver='lm'`。
  隔离 A3 **0.13→0.97**。**全链路 MATLAB 复核中**(`run_precision_scan('theta','A3',template_primary)` 期望 gain≈1)。
- **✓ A1 legacy θ-恢复已验**(0.20→0.208,gain≈1)。
- **待办**:① A3 全链路复核通过 → 能力表 A3 转 ✓ + 重绘 fig7/8。② **A4/B5**(legacy 失败→无 seed→仍锁)需
  legacy-无关初值(强度质心粗定位 / LM 多起点 / 自迭代)。③ A2 噪声边界(20–40DN)。
- 复现命令(MATLAB):
  ```matlab
  cfg=cfg_default(); cfg.estimator_mode='template_primary';
  cfg.template_primary_patterns={'A3','A4','B5'};
  for p={'A3','A4','B5'}
    run_precision_scan('theta', struct('pattern',p{1},'cfg',cfg, ...
        'theta_list',[0 0.05 0.10 0.15 0.20],'verbose',true));
  end
  ```
- Tier 1+:A1 legacy θ-恢复;A3 legacy 窄 z;A2 噪声-达标边界(20–40DN);
  多轮 u_rep;台 runout;coma σ_model。

## 6. 环境约束(必读)
- **legacy 路径仅 MATLAB**:Octave 无 `optimoptions`(任何已装包都没有)→ `fit_R7_only:95` 崩
  → `run_precision_scan('theta',...A2 legacy)` / 完整 legacy 流水线**无法在 Octave 跑**(非 bug)。
- **★ 模板路径可在 Octave 跑(本次新发现,供机理诊断)**:`pkg load image` 提供 `fspecial`(apply_PSF 的
  imgaussfilt shim 需要)与 `normxcorr2`(NCC),再给 `fit_template_center` 传 `opts.solver='lm'`
  (手写 LM,走 backslash,绕开 lsqnonlin/optimoptions)→ `simulate_feature_patch` + `fit_template_center`
  全程可跑。**本次 pixel-locking 机理实验就是这么做的**(直扫亚像素真中心打印 u_fit vs u_true)。
  注:Octave 用 LM 在 0.20 处增益 0.70,MATLAB 用 lsqnonlin 压到 ≈0 —— 都 ≪1,结论一致。
- 仿真噪声 **每帧确定性**:`simulate/core/add_background_and_noise.m:53` 做 `rng(params.seed)`。
- `code_test()`:MATLAB 18/18 绿;Octave 7/17 失败全为环境缺函数 + 1 个 rng 实现差异,非 bug。

## 7. 硬规则
1. 禁 `inv()`(用 QR/backslash;`test_no_inv_usage` 守护,已扫 solve/simulate/reliability)
2. 变量名带单位后缀(`_pix`/`_um`/`_mm`/`_mrad`/`_DN`)
3. 阈值全走 `cfg`,函数体禁魔法数
4. 默认 `legacy` 必须 bit-exact 不破坏
5. 新字段 alias-only,不重命名旧字段
6. struct array 字段集一致
7. 测试用 `assert`,不目视检查

## 8. 操作约束(仍生效)
- 只在 `claude/template-subpixel-antilock` 开发;**未经明确要求不建 PR**;
  不向其他分支推送(本新分支已获授权)。
- 模型 id 不得进 commit/PR/代码/产物。
- commit footer 结尾:`https://claude.ai/code/session_01LLWJMF3wbBhJA43hd2Bebs`。
- GitHub 仅经 MCP 工具,仓库范围仅 `fengwy519-cell/test`。

## 9. 关键文件索引
- `reliability/run_precision_scan.m` — modes `z|pattern|nframe|noise|theta`,输出三级精度
  (σ_frame px / σ_zmean px / σ_θ,U,bias mrad)。`theta` mode 正确(A2 legacy 0.20→0.205;A3 模板 0.20→0.008 锁死)。
- `reliability/probes/probe_template_pixel_locking.m` — 隔离 pixel-locking 探针(Octave 可跑,solver='lm'),
  扫注入 θ→增益曲线;IMPROVEMENT_PLAN §1.1 抗 locking 验证用。
- `reliability/precision_metrics_from_zres.m` — L1/L2 精度纯helper(单测过)。
- `reliability/run_precision_compare.m` / `run_precision_repeat.m` — legacy vs 模板 / 多seed。
- `reliability/run_sim_gap_suite.m` — 一键 gap 实验(⓪B2/B4 ①噪声 ②θ-恢复 ③误差棒);**有未解会话异常**。
- `reliability/run_characterization_suite.m` — 过夜 10 步表征。
- `reliability/run_zero_telecentric_bias_sweep.m` — 零斜率 QC(统计判据 zscore≤`cfg.zero_slope_qc_k_sigma`=2)。
- `reliability/run_nominal_validation.m` — 由 `task5_nominal_mc.m` 改名。
- `simulate/drivers/lookup_pattern_z_acceptance.m` — Task 7 验收门(默认 off→bit-exact)。
- `reliability/viz/report_figs.py` — matplotlib 出图(CJK 字体 wqy-zenhei)。
- `results/SIMULATION_RESULTS.md` + `results/figs/fig1..9.png` — 结果汇总(已订正)。
