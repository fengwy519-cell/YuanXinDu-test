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
3. **预览外圆。** 检查零位和离焦端的外圆完整性，设置中值滤波、阈值与扫描增量。寻优后检查 `02_Field_Quality.png`，单场解算后检查 `Summary.csv`。若仅有一场，程序在此结束。
4. **核对重叠区域。** 查看 `Match_Map.png` 和 `Overlap_Consistency.png`，确认同名图案对应同一物理位置。未确认或接缝未通过时，保留已有结果。复核后从单场记录继续。
5. **读取报告。** 确认后自动保存外圆法结果，回读原图，用边缘扩散函数（ESF）重新定位，独立筛选、融合并评定不确定度。完成后打开 `s.report`。

第二批七场采集示例选 **220 页**，Z 为 −2.5 至 +2.5 mm、步长 0.5 mm，每层 20 帧，零位第 101–120 页。像元 6.5 μm，方向 `-1 1`，中值滤波 5 × 5。预设只设置 Z 和帧数，滤波在预览中选择。标靶默认外半径为 500、250 μm，像方 NA 为 0.033。更换标靶时请核对[识别参数](toolbox/private/cfg_raw_measurement.m)。

## 接着上次计算

选择“继续解算”，或把下表中的文件路径传给 `telecentricity`。默认结果保存在原图目录下的 `Results/`，分阶段建目录。移动实验时请保持目录结构。

| 起点 | 还需要什么 | 从哪里继续 |
| --- | --- | --- |
| `01_ImageOptimization/center_quality.mat` | 同轮 `Studies/` | 单场解算 |
| `02_SingleFOV/Run_*/results.mat` | 进入 ESF 时需要原图 | 预览并确认配对 |
| `03_FieldFusion/Confirm_*/fusion.mat` | 同轮单场记录及原图 | 逐帧 ESF 定位 |
| `08_LocatorStudy/Run_*/locator_cache.mat` | 无需原图 | 重新筛选与融合 |
| `08_LocatorStudy/Run_*/locator.mat` | 同目录缓存供外圆法共同点对照，可选 | 复算不确定度并出报告 |

“外圆法复核”可检查原图、二值图、逐帧圆心、轨迹及图案取舍。复核结果另存。ESF 解算需使用未经人工取舍且未排除配对的确认版。若 ESF 重筛未通过，先查看 08 目录的 `Summary.csv` 和 `Seams.csv`，再核查有效图案、接缝配对及共同有效层。

## 输出与复算

```matlab
if ~isempty(s.report)
    disp(s.summary(:,{'relative_xy_mrad','u_cond_mrad','U_cond_k2_mrad'}))
    web(s.report,'-browser')
end
% 已有定位记录时，独立重建报告
% s2 = telecentricity(s.locator_file);
```

- `s.outer_dir` 指向 04 目录中的二值外圆法汇总。ESF 最终结果在 **`09_ESFReport/Run_*/Report.html`**，并提供 `esf_report.mat` 和 `Tables/`。
- `Summary.csv` 给出相对远心度 T、标准不确定度 u 和 U = 2u，单位均为 mrad。T 是实测范围内校正后任意两个代表点的二维主光线倾角差模长最大值的一半。
- `Points.csv`、`Winners.csv`、`Seams.csv` 分别用于核查代表点、极值点对保持情况和接缝。U 对应单次扫描、当前有效点及匹配条件。报告中标为待复核的接缝应结合图像和轨迹检查。

## 自检与打包

```matlab
addpath(fullfile(pwd,'toolbox'))
telecentricity('selftest')
file = build_toolbox();  % 可选，在分支根目录运行，MATLAB R2023a 或更新版本
```

自检使用临时合成数据检查采集设置、TIFF 排序与页数、定位、单场筛选和跨场融合。打包脚本在根目录生成 `CameraTelecentricity.mltbx`，安装后直接运行 `telecentricity`。

本分支取自 [main 的 V0.9.10 实测流程](https://github.com/fengwy519-cell/YuanXinDu-test/tree/e408bf538b119b26ed930f792a39b4a25080b567/measurement)，沿用原目录编号和计算记录格式，以便读取既有结果。新生成的定位缓存只保存本流程需要的观测。实验前仿真、定位方法对比、专项诊断及历史报告保留在 [main](https://github.com/fengwy519-cell/YuanXinDu-test/tree/main)。
