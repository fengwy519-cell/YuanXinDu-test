# 相机法相对远心度工具箱

从多视场 Z 扫描图像解算二维相对远心度，输出最大倾角差点对、单次扫描条件不确定度及可打印的 HTML 报告。适用于透射照明、亮背景暗圆标靶、相机沿像方 Z 轴移动、视场沿 X 方向重叠拼接的实验。

[开发日志与第二批验证数据](DEVELOPMENT_LOG.md) · [日常解算版](https://github.com/fengwy519-cell/YuanXinDu-test/tree/toolbox)

本目录保留完整验证流程。第二批 0 DN 独立解算得到 80 点、32 对，T = 0.403750 mrad，U(k=2) = 0.122124 mrad。三档迭代 ESF 的最大差点对均为 F1/ID8 与 F5/ID5。

**V1.4.1 新实验默认使用自动迭代 ESF**。第二批七视场数据选“新实验 → 220 页 · 自动迭代 ESF”。要复现已核对的历史结果，选“220 页 · 复现 V1.2 第二批”。从 MAT 续算会保留存档定位结果。若已有 V1.2 的确认记录，可直接做[阈值稳定性检查](#阈值稳定性检查)，省去手动重复运行。

## 启动

需要 MATLAB 桌面环境和 Image Processing Toolbox。将当前目录切换到主分支的 `esf/` 文件夹，运行

```matlab
addpath(fullfile(pwd,'toolbox'))
s = telecentricity();
```

只需添加 `toolbox/`。内部算法置于 `private/`，无需另加路径。已知原图目录时也可直接调用 `s = telecentricity('D:\Scan02');`。运行时会提示核对采集参数、定位质量和重合图案。

## 新实验

1. **准备原图。** 每场一个单通道 16 位多页 TIFF，按实际台面 X 坐标命名，例如 `X_24.3.tif`、`X_0.tif`、`X_-8.1.tif`。命名格式为 `sprintf('X_%g.tif',x_mm)`。同一轮数据放在同一目录，程序按 X 降序编号。各场保持相同裁切、Z 顺序及每层帧数，每层连续存放。
2. **选择“新实验”。** 核对 X 清单、零位页码、像元尺寸和方向符号。提供 220、90、330 页预设和自定义输入。自定义 Z 用空格分隔，至少 7 个不同位置且含一个零位，每层至少 2 帧。
3. **点击“开始 ESF 定位”。** Z=0 多帧投票确定参考图案和半径，清单保存到 `01_References/`。程序逐帧自动拟合二值外圆，用圆心确定灰度采样位置，再沿 72 条径向拟合边缘扩散函数（ESF）。只有 ESF 圆心进入跨 Z 拟合。全程无需手调阈值或扫描偏置。检查 `02_SingleFOV/Run_*/Summary.csv` 和 `Summary.png`。单视场解算到此结束。
4. **核对重叠区域。** 查看 `Match_Map.png` 和 `Overlap_Consistency.png`，确认同名图案对应同一物理位置。未确认或接缝未通过时，保留已有结果。复核后从单场记录继续。
5. **读取报告。** 确认后直接使用 ESF 观测完成场间偏置校正、去重和不确定度评定。完成后打开 `s.report`。

### 采集预设与定位

两种 220 页预设均为 −2.5 至 +2.5 mm，步长 0.5 mm，每层 20 帧，零位第 101–120 页。默认像元 6.5 μm，方向 `-1 1`。中值滤波窗口可选 1（关闭）、3 或 5。默认标靶外半径 500、250 μm，像方 NA 为 0.033。更换标靶时请核对[识别参数](toolbox/private/cfg_raw_measurement.m)。

| 预设 | 默认中值滤波 | 逐帧粗定位 | ESF |
| --- | --- | --- | --- |
| 220 页 · 自动迭代 | 5 × 5 | 每帧 IsoData 自动阈值 | 最多 10 轮 |
| 90 页、330 页、自定义 | 关闭 | 每帧 IsoData 自动阈值 | 最多 10 轮 |
| 220 页 · 复现 V1.2 第二批 | 5 × 5 | 自动阈值减 500 DN，沿用[存档参数](https://github.com/fengwy519-cell/YuanXinDu-test/blob/main/measurement/report_data/config.csv) | 单次 |

所有预设在建立零位参考图案时使用 IsoData 零偏置。第二批存档只记录了最终粗定位参数，最初建立参考图案时的偏置沿用原程序默认值。逐帧拟合保持参考半径不变。某帧粗定位失败时，先用同一视场、同一图案在该 Z 层的有效外圆圆心中位数。整层均失败时，回退到该图案的零位圆心。两种情况都继续尝试 ESF。

每轮以最新圆心从同一幅已预处理的灰度图重新采样，保持零位参考半径不变。保留至少 54 条对径有效的径线，圆心修正量 ≤ 0.001 px 即停止。该值是数值停止条件，不能用作定位精度。相对初始圆心的净位移超过采样半宽的 80%、径线不足或达到 10 轮仍未收敛时，记录失败，保留首轮诊断，最终圆心置空。单次复现模式沿用原筛选逻辑。

在 `02_SingleFOV/Run_*/Tables/frames.csv` 中，`first_u`、`first_v` 为首轮圆心，`esf_passes` 为实际轮数，`last_step_px` 为末轮修正量，`valid_rays` 为末轮有效径线数。`esf_status` 分别记录收敛、单次、未收敛、超出初始窗口和径线不足（`converged`、`single`、`not_converged`、`outside_window`、`esf_failed`）。按视场及 Z 层统计见同目录 `SeedSummary.csv`。

## 迭代收敛检查

主菜单选“迭代收敛检查”，打开 V1.2 及以上已确认的 `03_FieldFusion/Confirm_*/fusion.mat`，保留配套单场记录。也可运行 `a = telecentricity('convergence',s.fusion_file);`。旧记录需要原图，按 IsoData 零偏置进行一次完整定位，V1.4 默认模式可直接使用存档轨迹。旧版继续解算和图案复核沿用原停止条件。

| 方案 | 最大轮数 | 圆心修正量上限（px） |
| --- | ---: | ---: |
| A（V1.3） | 3 | 0.001 |
| B | 5 | 0.001 |
| C（V1.4 默认） | 10 | 0.001 |
| D | 10 | 0.005 |
| E | 10 | 0.010 |

每帧取首次满足条件的结果，各方案独立重做质量筛选与融合，并按五组共同集合复算。无法通过定位或超出窗口时立即停止。检查只写入 `11_ESFConvergence/Run_*/`，不自动选择参数。

- `summary.csv` 的 recovered 是相对 A 新增的定位成功数。结合有效图案数、Z 跨度、独立和共同集合的 T、U 判断是否改善。未通过的结果保留原因。
- 与 C 逐组配对。frame_p95_px 为双方均定位成功的圆心差 P95。angle_p95_mrad 和 angle_max_mrad 按双方合格图案、共同保留帧和层，对圆心差随 Z 的斜率作小角度换算，表示单图案倾角变化。配对数量各组可能不同，C 只作为数值参照。
- `layers.csv` 按 Z 和图案类型统计恢复情况，`patterns.csv` 给出每个图案的有效层数、跨度和残差，`common.csv` 标识共同代表点和偏置支持。
- `passes.csv` 按轮统计实际参与数、有效更新数、当轮收敛数和修正量分布。各轮参与集合不同。`convergence.mat` 的 trace 保存每轮有效更新，检查振荡时可比较连续两轮的位移方向和幅度。NaN 表示无有效更新。

## 阈值稳定性检查

**V1.4.1 第二批验证**　使用第 4 项“阈值稳定性检查”。同一轮只运行一次。先看 `10_ESFStability/Run_*/Validation.html`。零偏置应与同一输入的方案 C 一致（T 约 0.40375 mrad、U 约 0.122124 mrad、80 点、32 对）。不一致时先核对输入、扫描顺序、中值窗口与确认记录。

- `iterative.csv` 仅比较最多 10 轮、0.001 px 的三档结果。查看三组是否全部有效、T 和 U 的极差、观测及配对身份变动。共同集合以 0 DN 的代表点为准，仅取三个迭代方案的交集，身份见 `shared.csv`。零偏置融合失败时此项不可比。
- `layers.csv` 按 Z 和偏置列出成功、超过 3 轮后恢复、未收敛及实际进入轨迹拟合的图案帧数。后者按帧保留和层参与拟合统计，包含最终未通过图案质量检查的轨迹。优先看两端。
- 以下 `summary.csv`、`spread.csv` 仍使用含单次 ESF 的六组对照，共同集合口径与三组不同。

此项为可选诊断。主菜单选择“阈值稳定性检查”，打开 V1.2 及以上正式确认的 `03_FieldFusion/Confirm_*/fusion.mat`，保留配套的 `02_SingleFOV/Run_*/results.mat` 和原始 TIFF。已完成多视场解算时也可直接运行

```matlab
a = telecentricity('audit',s.fusion_file);
disp(a.iterative)
web(a.report,'-browser')
```

程序先核对原记录，再比较 IsoData −500、0、+500 DN 下的单次和迭代 ESF。每个偏置重新读取整批原图一次，单次方案复用首轮拟合并独立重做质量筛选。三档偏置只用于逐帧粗定位，零位参考图案、半径、配对身份和模拟设置保持一致。结果另存于 `10_ESFStability/Run_*/`，不改正式报告，不自动挑选偏置。

1. 先看 `spread.csv`。每种方法应有 3 次有效结果。`T_span_mrad`、`U_span_mrad` 为三个偏置下最大值与最小值之差。`frame_p95_px` 和 `frame_max_px` 统计六组均能定位的图案帧中，每帧三个初值结果两两距离最大值的 P95 和最大值。
2. 再看 `summary.csv` 的合格观测数、配对数、代表点数及未收敛数。若结果变化范围缩小，同时大量图案退出，须检查实际覆盖。用 `patterns.csv` 定位各组的失效图案、跨 Z 拟合残差和倾角。
3. 对照 `common_T`、`common_U_k2`（mrad）及其极差。程序取六组共同保留的帧和有效层，固定原确认记录中仍合格的代表点和共同配对，重新计算倾角、场间偏置及条件不确定度。身份见 `common.csv`。若共同数据不足或未通过门限，查看 `common_status`。任一组缺失时对应极差为 NaN，不能据此判断稳定。
4. 若共同集合的差异很小，独立筛选的差异仍大，优先排查筛选、回退与代表点切换。若原图复算或图案身份不一致，程序会停止。三档对照只衡量本批次的初值敏感性，测量准确度另见[后续靶面倾斜仿真计划](TILT_VALIDATION.md)。

### 核对第二批历史结果（V1.2 单次模式）

按计算顺序比较[历史单场记录](https://github.com/fengwy519-cell/YuanXinDu-test/blob/main/measurement/report_data/fields.csv)和[接缝记录](https://github.com/fengwy519-cell/YuanXinDu-test/blob/main/measurement/report_data/seams.csv)，可找到差异最先出现的环节。以下数值仅用于核对。

| 环节 | 历史结果 | 本轮核对位置 |
| --- | --- | --- |
| 各场参考图案数 | 15、15、17、18、18、17、18，共 118 | 单场 `Summary.csv` 的 `detected` |
| 各场合格观测数 | 13、15、15、18、18、11、18，共 108 | 同表 `qualified` |
| F1/F2 至 F6/F7 配对数 | 5、5、6、6、3、4，共 29 对 | 报告 `Tables/Seams.csv` 的 `n_fit` |
| 去重后结果 | 79 点，T = 0.4191 mrad，U(k=2) = 0.1175 mrad | 报告 `01_Summary.png` |

若参考图案一致但合格数有差异，先查看 `02_SingleFOV/Run_*/Tables/SeedSummary.csv`。每行对应一个视场的一层 Z，按图案帧统计本帧外圆（`frame`）、同层中位数（`layer_median`）、零位回退（`reference`）和 ESF 成败次数。再查同目录 `frames.csv` 的 `seed_u`、`seed_v`、`seed_source`、`coarse_reason`、`coarse_dn`。最终圆心在 `u`、`v`，帧筛选结果在 `stat_keep`。

## 接着上次计算

选择“继续解算”，或把下表中的文件路径传给 `telecentricity`。默认结果保存在原图目录下的 `Results/`，分阶段建目录。移动实验时请保持目录结构。

| 起点 | 还需要什么 | 从哪里继续 |
| --- | --- | --- |
| `02_SingleFOV/Run_*/results.mat` | 无需原图 | 预览并确认 ESF 配对 |
| `03_FieldFusion/Confirm_*/fusion.mat` | 同轮单场记录 | 保存定位记录并出报告 |
| `08_LocatorStudy/Run_*/locator.mat` | 无需原图或外圆法缓存 | 复算不确定度并出报告 |

选择“图案复核”可查看逐帧原图、ESF 采样灰度图、圆心、轨迹及图案取舍。图像预览需要原图。取舍结果另存，正式报告仍使用未人工取舍、未排除配对的确认版。若无有效图案，先核查零位层能否识别完整圆，再检查各图案有效 Z 层数、帧间重复性和拟合残差。

### 兼容旧实验

工具箱 1.2 恢复逐帧外圆初值。图案复核按存档初值重放，1.1 的记录仍使用固定零位初值。汇总图与报告标明初值来源。复现旧报告请优先使用原 `locator.mat`。原版的 `center_quality.mat`（需配套 `Studies/`）、外圆法 `results.mat` 和 `fusion.mat` 仍支持续算，进入旧版 ESF 重定位时需要原图。已有 `locator_cache.mat` 可免读原图重筛。

## 输出与复算

```matlab
if ~isempty(s.report)
    disp(s.summary(:,{'relative_xy_mrad','u_cond_mrad','U_cond_k2_mrad'}))
    web(s.report,'-browser')
end
% 已有定位记录时，独立重建报告
% s2 = telecentricity(s.locator_file);
```

- `s.fusion_dir` 指向 04 目录中的融合汇总。ESF 最终结果在 **`09_ESFReport/Run_*/Report.html`**，并提供 `esf_report.mat` 和 `Tables/`。
- `Summary.csv` 给出相对远心度 T、标准不确定度 u 和 U = 2u，单位均为 mrad。T 是实测范围内校正后任意两个代表点的二维主光线倾角差模长最大值的一半。
- `Points.csv`、`Winners.csv`、`Seams.csv` 分别用于核查代表点、极值点对保持情况和接缝。U 对应单次扫描、当前有效点及匹配条件。报告中标为待复核的接缝应结合图像和轨迹检查。

## 自检与打包

```matlab
addpath(fullfile(pwd,'toolbox'))
telecentricity('selftest')
file = build_toolbox();  % 可选，在分支根目录运行，MATLAB R2023a 或更新版本
```

自检使用临时合成数据检查采集设置、TIFF 排序与页数、ESF 定位、单场筛选和跨场融合，覆盖多初值收敛、失败处理、六组稳定性对照、初值回退、与旧版逐帧定位对照、带 ±6.5 px 公共位移的双视场算例（约 0.65 mrad）及移除原图后的定位记录复算。打包脚本在根目录生成 `CameraTelecentricity.mltbx`，安装后直接运行 `telecentricity`。

本分支取自 [main 的 V0.9.10 实测流程](https://github.com/fengwy519-cell/YuanXinDu-test/tree/e408bf538b119b26ed930f792a39b4a25080b567/measurement)，沿用原目录编号和计算记录格式，以便读取既有结果。实验前仿真、定位方法对比、专项诊断及历史报告保留在 [main](https://github.com/fengwy519-cell/YuanXinDu-test/tree/main)。
