# 相机法全视场相对远心度测量

本项目用相机沿 Z 轴扫描，测量圆形图案的像心随离焦量的变化。通过相邻视场的重合图案校正场间倾角偏置，得到实测范围内的二维相对远心度、最大倾角差点对和单次扫描条件不确定度。

| 工作阶段 | 解决的问题 | 入口 |
| --- | --- | --- |
| 实验前 · 方案设计与仿真 | 已知倾角时，图案尺寸、离焦范围和噪声怎样影响反算精度？ | [设计与仿真](#实验前的设计与仿真) |
| 实验后 · 数据解算与分析 | 拿到多视场 TIFF 后，怎样定位、筛选、拼接并生成测量报告？ | [实测操作](#从原始图像到测量报告) |

只需要日常解算时，可使用独立的 [MATLAB 工具箱分支](https://github.com/fengwy519-cell/YuanXinDu-test/tree/toolbox)。下文的菜单编号对应 **main 分支**。本仓库提供汇总数据和图表，原始 TIFF 与各阶段 MAT 文件由实验产生，需自行保留。

## 从原始图像到测量报告

**日常解算选菜单 14，进入迭代 ESF。** 选择新实验、核对 TIFF 采集参数、复核单场结果和重叠配对，确认后查看 `Report.html`。第二批使用 220 页自动迭代方案，IsoData 0 DN，最多 10 轮，停止限 0.001 px。详见 [ESF 使用与验证](esf/README.md) 和 [开发日志](esf/DEVELOPMENT_LOG.md)。

使用带桌面界面的 MATLAB 和 Image Processing Toolbox。将当前文件夹切换到仓库根目录，运行

```matlab
session = run_telecentricity_measurement();
```

## 复现 V0.9.10 历史结果

**下述步骤仅用于历史流程，依次选 1 → 12 → 13。** 每次调用只进入一个菜单，完成一步后重新运行上面的命令。菜单 1 已能给出二值外圆法结果。采用灰度边缘扩散函数（ESF）定位时，最终读数取自菜单 13。

### 1. 整理数据

- 每次扫描单独建目录，每个 X 位置放一个多页、单通道、16 位灰度 TIFF。保留原始亮背景和暗圆图案，各场使用相同的裁切位置、图像尺寸、Z 序列和帧数。
- 按 `sprintf('X_%g.tif', x_mm)` 命名。程序只读取所选目录本层，按 X 从大到小编号。用实际台面坐标替换 FOV 序号，避免额外的正号、末尾零或后缀。
- 同一 Z 的所有帧连续存放。按采集顺序输入 Z 坐标，至少 7 个不同位置，恰好包含一个 0。每层帧数相同且至少 2 帧。页数正确仍需核对扫描方向。

第二批七视场的文件名如下，分别对应 F1 至 F7。

```text
X_24.3.tif  X_16.2.tif  X_8.1.tif  X_0.tif  X_-8.1.tif  X_-16.2.tif  X_-24.3.tif
```

### 2. 菜单 1 · 从 TIFF 到确认版融合记录

选择原图目录，按采集记录填写参数。第二批数据选择**自定义 Z 坐标和帧数**，对话框内直接填数字。

| 参数 | 第二批实测示例 |
| --- | --- |
| Z 坐标（mm） | `-2.5 -2 -1.5 -1 -0.5 0 0.5 1 1.5 2 2.5` |
| 每层帧数 | 20，共 220 页/视场，零位为第 101–120 页 |
| 像元尺寸（μm） | 6.5 |
| U、V 对应 X、Y 的方向符号 | `-1 1` |
| 输出根目录 | 留空，在原图目录的 `Results/` 下新建本次实验目录 |

菜单中的 90 页和 330 页预设分别对应 9 × 10 和 11 × 30。换相机或改变安装方向后，重新核对像元尺寸和方向符号。第二批存档采用 5 × 5 中值滤波，最终推荐为 IsoData 偏置 −500 DN。偏置是该轮寻优结果，预览中的扫描增量相对于当前设定值。详见[采集参数](measurement/report_data/config.csv)和[各场坐标](measurement/report_data/fields.csv)。

| 阶段 | 操作与检查 | 续算所需文件 |
| --- | --- | --- |
| 01 图像寻优 | 在阈值预览中检查零位和离焦图案，确认外圆完整。核对 `FOV_Manifest.csv`、`02_Field_Quality.png` 和推荐方案 | `01_ImageOptimization/center_quality.mat` 及同轮 `Studies/` |
| 02 单视场 | 看 `Summary.csv`、`Summary.png`，检查各场合格图案数、有效层数与轨迹拟合。只有一个视场时到此结束 | `02_SingleFOV/Run_*/results.mat` |
| 03 跨视场 | 在预览中逐对核对 `Match_Map.png` 与 `Overlap_Consistency.png`，确认配对为同一物理图案后继续 | `03_FieldFusion/Confirm_*/fusion.mat` |
| 04 外圆法汇总 | 检查测量结果、图案取舍和场间偏置补偿图 | `04_FinalResults/Confirm_*/` 是汇报副本，继续计算请保留 02、03 |

预览不能通过时，先检查相邻视场是否有足够重叠、方向符号是否正确、同名图案是否有足够的共同有效 Z。配对和图案取舍应有独立的图像或轨迹证据。**菜单 12 要求使用已通过核验、未经人工取舍且未排除配对的 Confirm 记录**，请保留这一版。

### 3. 菜单 12 · ESF 重新定位

选择上一步的 `Confirm_*/fusion.mat`。程序读取配套的 `results.mat` 和原图，逐帧核对外圆初值，沿 72 个方向拟合局部灰度过渡，再独立执行帧筛选、跨 Z 拟合和多视场融合。目录迁移后按提示指定同轮单场记录和 TIFF 目录。

在 `08_LocatorStudy/Run_*/Summary.csv` 中核对“扩散函数”行的 `valid` 和 `reason`。保留同目录的 `locator.mat` 和 `locator_cache.mat`。前者用于出报告，后者可免读原图重做定位后的分析，也用于原法共同点对照。

### 4. 菜单 13 · 查看最终结果

选择 `08_LocatorStudy/Run_*/locator.mat`，打开新建的 **`09_ESFReport/Run_*/Report.html`**。报告重拟合已用观测，重放存档模拟，并检查接缝与代表点选择的影响。无需再次读取 TIFF。

| 文件 | 重点看什么 |
| --- | --- |
| `Tables/Summary.csv` | `relative_xy_mrad`、`u_cond_mrad`、`U_cond_k2_mrad`、实测跨度和待复核接缝数 |
| `Tables/Points.csv`、`Tables/Winners.csv` | 独立代表点、控制最大差的点对、模拟中各点对出现的频率 |
| `Tables/Seams.csv` | 各接缝的一致性和共同有效层变化带来的影响 |
| `esf_report.mat` | 完整结果结构体 `d`，用于后处理 |

已有定位结果时，可在仓库根目录直接复算报告。

```matlab
addpath(fullfile(pwd,'measurement'))
d = run_esf_report();       % 选择 locator.mat，也可以传入文件路径
if ~isempty(d)
    disp(d.Summary)
    disp(fullfile(d.output,'Report.html'))
end
```

## 解算原理与结果解释

对每个图案，先计算各有效 Z 层的平均圆心，再分别对 U、V 随 Z 的轨迹作带截距的直线拟合。将斜率（px/mm）按像元尺寸与坐标方向换算为二维主光线倾角。用相邻视场同名图案的倾角差估计场间偏置，每个物理图案保留一个代表。设校正后的倾角向量为 $Q_i$，则

$$
T = \frac{1}{2} \max_{i<j} \lVert Q_i-Q_j \rVert_2 .
$$

全场共同倾角在两点相减时抵消。报告使用实际代表点的覆盖范围，条件扩展不确定度为 $U=2u$。读数时一并检查有效点分布、接缝和极值点对保持率。独立重扫、位移台姿态及标定等额外影响需另行评定。

**第二批实测示例**　7 个视场、1,540 帧，ESF 去重后保留 79 个物理图案，X、Y 跨度为 59.81、5.36 mm。最大差点对为 F3/ID13 与 F7/ID15，得到 **T = 0.4191 mrad，U = 0.1175 mrad（k = 2）**。这些数值用于核对同一批数据，其他批次应按各自的采集记录和有效覆盖解读。

[ESF 定位原理](measurement/ESF_METHOD.md) · [实测报告与图表](measurement/ESF_RESULTS.md) · [汇总数据](measurement/report_data/) · [不确定度计算](measurement/UNCERTAINTY_CALCULATION.md)

## 续算与专项分析

| 手头已有的数据或目的 | main 菜单 |
| --- | --- |
| 只做图像寻优，或对已有 `study_manifest.mat` 重新排名 | 2 或 5 |
| 从 `center_quality.mat` 继续单场解算，或从 `results.mat` 开始融合 | 3 或 4 |
| 补绘重合图，或查看已保存的参数及汇总 | 6 或 7 |
| 逐帧看定位、轨迹和取舍，保存复核结果 | 8 |
| 分析单扫不确定度、阈值对照或独立重扫 | 9 |
| 排查轨迹非线性，或比较外圆灰度与局部焦面 | 10 或 11 |
| 从确认融合记录或 `locator_cache.mat` 重新分析，或从 `locator.mat` 出报告 | 12 或 13 |

[分步调用与第一批六场示例](measurement/HOW_TO_USE.md) · [图表说明](measurement/FIGURE_GUIDE.md) · [轨迹分析](measurement/TRAJECTORY_AUDIT.md) · [开发记录](measurement/DEVELOPMENT_LOG.md)

## 实验前的设计与仿真

实验前先确定相机采样、标靶图案和离焦扫描范围，再向合成图像注入已知倾角，检验不同图案的定位误差、反算偏差和不确定度覆盖情况。这个阶段可以独立运行。实测流程直接从 TIFF 开始，无需先生成仿真数据。

| 目录 | 工作内容 |
| --- | --- |
| [solve/](solve/) | 设计参数、圆环和十字定位、斜率反算、误差预算与仿真判定 |
| [simulate/](simulate/) | 根据标靶、离焦模糊、采样和噪声模型生成图像 |
| [reliability/](reliability/) | 重复仿真、参数扫描、偏差与不确定度覆盖分析 |
| [demos/](demos/) · [tests/](tests/) · [results/](results/) | 示例、验证脚本和历史仿真结果 |
| [measurement/](measurement/) | 实验后建立的实测处理流程，含多视场数据管理、筛选、拼接、ESF 与报告 |

从仓库根目录运行 A2 图案的端到端仿真示例，结果写入 `output/e2e_demo/` 下的新目录。

```matlab
addpath(fullfile(pwd,'demos'))
final = run_end_to_end_demo();
```

早期方案采用 2.5 μm 像元，仿真规格和判定逻辑见[设计规格](PROJECT_SPEC.md)。第二批实测采用 6.5 μm 像元，并以多视场校正后的最大二维倾角差的一半作为测量量。两阶段的参数、结果及不确定度口径应分别使用。

[仿真操作手册与环境要求](HOW_TO_USE.md) · [仿真架构](ARCHITECTURE.md) · [模型误差分析](SIGMA_MODEL.md) · [测试说明](tests/README.md)
