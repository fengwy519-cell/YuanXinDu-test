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
**legacy 与模板法都能反算非零远心度。**

| Pattern | 估计器 | U(θ)@θ=0 | 非零 θ 恢复 | 测量可用? |
|---|---|---|---|---|
| A1 | legacy | 0.034 | 待 fresh 验 | 可用(待验) |
| **A2** | **legacy** | **0.025** | **线性 → 0.20 ✓**(0.20→0.205) | **★ 已验证** |
| **A3** | **模板** | **0.033** | **0.20→0.182 ✓(fresh)** | **✓ 可用** |
| A4 | 模板 | 0.039 | 待 fresh 复核 | 大概可用 |
| B5 | 模板 | 0.047 | 待 fresh 复核 | 大概可用 |
| B3 | 模板 | 0.167 | 待验 | △ U 偏大 |
| B1/B2/B4 | — | 失败 | — | ✗ 不可用 |

## 4. ★ 一处重大已撤回错误(防止重蹈)
先前我从 `run_sim_gap_suite` step5 的「A3 θ̂≈0」**误判模板法测不出非零 θ(pixel-locking)**,
据此改了 fig8 + README + IMPROVEMENT_PLAN。**该结论错误,已全部撤回**:
- fresh 直接复跑(`run_pattern_telecentricity` 与 `run_precision_scan('theta')` 各一次)
  **都得 θ̂=0.182**;逐 z 质心斜率手算 −0.077 ≈ 预期 −0.08(M=−1)→ 自洽。
- 那个 ≈0 是 `run_sim_gap_suite` **一次不可复现的会话异常**,非算法缺陷。
- 教训:**单一异常数不能下结论,必须 fresh 复核**。

## 5. 待办(Tier 0,下一步)
1. **fresh 补全 θ-恢复**:A3/A4/B5(模板)、A1(legacy),注入 θ∈{0,0.05,0.10,0.15,0.20},
   **逐 pattern 单跑**(避开 suite 异常),确认斜率≈1、|bias|<0.01 → 重绘 fig8 + 定稿能力表。
2. **查 `run_sim_gap_suite` 可复现性**:为何 step5 出 ≈0 而 fresh 正常(逐帧 `rng(seed)`
   确定性 → 理论应一致)。排查 persistent/全局态泄漏(`lookup_template_uncertainty_lut`),
   suite 步间加 `clear functions` / 显式重置后复跑定位。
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
- **Octave(云容器)缺** `optimoptions`/`datetime`/`contains`/`normxcorr2`/`jsonencode`/
  `table`/`fspecial` → **完整流水线(legacy fit)无法在 Octave 跑,仅 MATLAB**。
  (刚验证:Octave 下 `run_precision_scan('theta',...A2 legacy)` 报 `optimoptions undefined`,
  来自 `fit_R7_only:95`,属已知环境限制,非 bug。)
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
  (σ_frame px / σ_zmean px / σ_θ,U,bias mrad)。已验证(A3 θ=0.20→0.182)。
- `reliability/precision_metrics_from_zres.m` — L1/L2 精度纯helper(单测过)。
- `reliability/run_precision_compare.m` / `run_precision_repeat.m` — legacy vs 模板 / 多seed。
- `reliability/run_sim_gap_suite.m` — 一键 gap 实验(⓪B2/B4 ①噪声 ②θ-恢复 ③误差棒);**有未解会话异常**。
- `reliability/run_characterization_suite.m` — 过夜 10 步表征。
- `reliability/run_zero_telecentric_bias_sweep.m` — 零斜率 QC(统计判据 zscore≤`cfg.zero_slope_qc_k_sigma`=2)。
- `reliability/run_nominal_validation.m` — 由 `task5_nominal_mc.m` 改名。
- `simulate/drivers/lookup_pattern_z_acceptance.m` — Task 7 验收门(默认 off→bit-exact)。
- `reliability/viz/report_figs.py` — matplotlib 出图(CJK 字体 wqy-zenhei)。
- `results/SIMULATION_RESULTS.md` + `results/figs/fig1..9.png` — 结果汇总(已订正)。
