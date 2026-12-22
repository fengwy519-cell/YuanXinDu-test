# 相机法相对远心度工具箱

从多视场 Z 扫描图像解算二维相对远心度，输出最大倾角差点对、单次扫描条件不确定度及可打印的 HTML 报告。适用于透射照明、亮背景暗圆标靶、相机沿像方 Z 轴移动、视场沿 X 方向重叠拼接的实验。

## 启动

需要 MATLAB 桌面环境和 Image Processing Toolbox。下载本分支，将当前目录切换到包含本文件的文件夹，运行

```matlab
addpath(fullfile(pwd,'toolbox'))
s = telecentricity();
```

只需添加 `toolbox/`。内部算法置于 `private/`，无需另加路径。已知原图目录时也可直接调用 `s = telecentricity('D:\Scan02');`。运行时会提示核对采集参数、定位质量和重合图案。

## 新实验

1. **准备原图。** 每场一个单通道 16 位多页 TIFF，按实际台面 X 坐标命名，例如 `X_24.3.tif`、`X_0.tif`、`X_-8.1.tif`。命名格式为 `sprintf('X_%g.tif',x_mm)`。同一轮数据放在同一目录，程序按 X 降序编号。各场保持相同裁切、Z 顺序及每层帧数，每层连续存放。
2. **选择“新实验”。** 核对 X 清单、零位页码、像元尺寸和方向符号。提供 220、90、330 页预设和自定义输入。自定义 Z 用空格分隔，至少 7 个不同位置且含一个零位，每层至少 2 帧。
3. **点击“开始 ESF 定位”。** 程序只在 Z=0 层使用 Otsu 自动分割，按多帧投票获得参考图案的位置和半径，保存在 `01_References/`。随后对所有帧（包括零位）直接从灰度图拟合 72 条径向边缘扩散函数，计算亚像素圆心。无需手动设置灰度阈值、扫描偏置或预先完成外圆法融合。检查 `02_SingleFOV/Run_*/Summary.csv` 和 `Summary.png`。单视场解算到此结束。
4. **核对重叠区域。** 查看 `Match_Map.png` 和 `Overlap_Consistency.png`，确认同名图案对应同一物理位置。未确认或接缝未通过时，保留已有结果。复核后从单场记录继续。
5. **读取报告。** 确认后直接使用 ESF 观测完成场间偏置校正、去重和不确定度评定。完成后打开 `s.report`。

第二批七场采集示例选 **220 页**，Z 为 −2.5 至 +2.5 mm、步长 0.5 mm，每层 20 帧，零位第 101–120 页。像元 6.5 μm，方向 `-1 1`。220 页预设沿用该批次的 5 × 5 中值滤波，其他预设默认关闭。采集参数中可将窗口改为 1（关闭）、3 或 5。标靶默认外半径为 500、250 μm，像方 NA 为 0.033。更换标靶时请核对[识别参数](toolbox/private/cfg_raw_measurement.m)。

## 接着上次计算

选择“继续解算”，或把下表中的文件路径传给 `telecentricity`。默认结果保存在原图目录下的 `Results/`，分阶段建目录。移动实验时请保持目录结构。

| 起点 | 还需要什么 | 从哪里继续 |
| --- | --- | --- |
| `02_SingleFOV/Run_*/results.mat` | 无需原图 | 预览并确认 ESF 配对 |
| `03_FieldFusion/Confirm_*/fusion.mat` | 同轮单场记录 | 保存定位记录并出报告 |
| `08_LocatorStudy/Run_*/locator.mat` | 无需原图或外圆法缓存 | 复算不确定度并出报告 |

选择“图案复核”可查看逐帧原图、ESF 采样灰度图、圆心、轨迹及图案取舍。图像预览需要原图。取舍结果另存，正式报告仍使用未人工取舍、未排除配对的确认版。若无有效图案，先核查零位层能否识别完整圆，再检查各图案有效 Z 层数、帧间重复性和拟合残差。

### 兼容旧实验

工具箱 1.1 起，新实验采用零位参考圆作为 ESF 采样初值，直接按 ESF 观测筛选。旧版逐帧二值外圆初值、参考图案清单及有效帧可能与新版不同，重新处理原图时结果可能变化。复现旧报告请优先使用原 `locator.mat`。原版的 `center_quality.mat`（需配套 `Studies/`）、外圆法 `results.mat` 和 `fusion.mat` 仍支持续算，进入旧版 ESF 重定位时需要原图。已有 `locator_cache.mat` 可免读原图重筛。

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

自检使用临时合成数据检查采集设置、TIFF 排序与页数、ESF 定位、单场筛选和跨场融合，包含真值 0.65 mrad 的双视场算例及移除原图后的定位记录复算。打包脚本在根目录生成 `CameraTelecentricity.mltbx`，安装后直接运行 `telecentricity`。

本分支取自 [main 的 V0.9.10 实测流程](https://github.com/fengwy519-cell/YuanXinDu-test/tree/e408bf538b119b26ed930f792a39b4a25080b567/measurement)，沿用原目录编号和计算记录格式，以便读取既有结果。实验前仿真、定位方法对比、专项诊断及历史报告保留在 [main](https://github.com/fengwy519-cell/YuanXinDu-test/tree/main)。
