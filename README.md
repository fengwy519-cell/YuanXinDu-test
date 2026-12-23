# 相机法相对远心度工具箱

V1.5.1 提供一条解算流程。输入相机沿 Z 轴扫描的多视场 TIFF，逐帧用迭代 ESF 定位圆心，拟合跨 Z 轨迹，利用重叠图案校正场间倾角偏置并去重，输出全场相对远心度 T、最大差点对和单次扫描条件扩展不确定度 U（k = 2）。

## 启动

使用 MATLAB 桌面版和 Image Processing Toolbox。解压后将当前目录切换到本文件所在目录，运行

```matlab
addpath(fullfile(pwd,'toolbox'))
s = telecentricity();
if ~isempty(s.report)
    web(s.report,'-browser')
end
```

已知原图目录时可直接调用 `s = telecentricity(folder)`。如已安装其他版本，用 `which telecentricity -all` 检查当前入口。使用 MATLAB R2023a 或更新版本时，可在本目录运行 `build_toolbox()`，生成 `CameraTelecentricity.mltbx`。

## 从原图到报告

1. **准备图像。** 每个 X 位置对应一个单通道 16 位多页 TIFF，亮背景、暗圆标靶。用实际台面位置按 `sprintf('X_%g.tif',x_mm)` 命名，如 `X_24.3.tif`、`X_0.tif`、`X_-8.1.tif`。同一次扫描的文件放在同一目录，保持裁切、Z 顺序和每层帧数一致。程序按 X 降序编号，相邻视场须有重合图案。
2. **设置扫描参数。** 选择目录后，程序自动读取各视场的 TIFF 页数。等间距扫描只需核对起点、终点和步长。每层帧数留空即可自动计算，也可手填核对。确认界面显示的 Z 顺序和零位页码后，点击“开始 ESF 定位”。
3. **核对单场结果。** 查看 `02_SingleFOV/Run_*/Summary.png` 和 `Summary.csv`，检查每个视场的合格图案数。仅有一个视场时流程在此结束。若中途退出，可用 `s = telecentricity(s.results_file)` 或传入该目录下 `results.mat` 的完整路径继续融合。续算仅接受相同定位设置的单场记录。
4. **确认跨场配对。** 在 `03_FieldFusion/Preview_*/` 中打开 `Match_Map.png` 和 `Overlap_Consistency.png`，核对每对图案是否来自同一物理位置。无法通过融合检查时，先查看 `Overlap.csv` 和 `PairAudit.csv`。确认配对后才生成正式报告。

### 如何输入 Z 坐标

| 采集方式 | 操作 |
| --- | --- |
| 正向等间距 | 起点填 `-2.5`，终点填 `2.5`，步长填 `0.5`，自动生成 11 层 |
| 反向等间距 | 交换起点和终点，步长仍填正数 |
| 非等间距或特殊顺序 | 选择“自定义坐标”，可从 Excel 粘贴一列数据，也可用空格、逗号、分号分隔，按输入顺序读取 |

Z 坐标以 mm 为单位，至少 7 层，包含一个零位，各层坐标互不重复。每层连续采集相同帧数，至少 2 帧。步长须使扫描恰好到达终点。例如每场 220 页、11 层时，程序算出每层 20 帧。若零位是第 6 层，对应第 101–120 页。请按采集记录核对，单凭页数无法判断方向或实际 Z 间隔。

默认像元尺寸为 6.5 μm，U 与 X 反向，V 与 Y 同向，标靶外半径为 500、250 μm。中值滤波统一默认 5×5，可选 3×3 或关闭。复算旧数据时请保持滤波设置与原记录一致。

## 查看结果

默认在原图目录的 `Results/` 下新建本次测量目录。最终文件集中在 `04_FinalResults/Confirm_*/`，可通过 `s.fusion_dir` 取得路径。

| 文件 | 用途 |
| --- | --- |
| `Report.html`、`01_Summary.png` | 查看 T、U、最大差点对和待复核接缝 |
| `01_测量结果汇总.xlsx` | 查阅各点倾角、图案取舍及视场偏置 |
| `Tables/Summary.csv` | 读取 `relative_xy_mrad`、`u_cond_mrad` 和 `U_cond_k2_mrad` |
| `Tables/Points.csv`、`Tables/Seams.csv`、`Tables/Winners.csv` | 核查代表点、接缝散布及模拟中的极值点对频率 |
| `esf_report.mat` | 保留报告数据、参数和模拟统计 |

T 为校正后所有代表点中最大二维倾角差的一半。U = 2u，使用 5000 次条件模拟，固定本次有效样本与匹配关系，未计入独立重扫及标定等分量。

## 定位设置

自动 IsoData 零偏置。零位多帧投票确定参考图案和半径。每帧的二值外圆提供初值，失败时依次采用同图案的同层中位圆心、零位圆心。每轮以新圆心在同一灰度图上沿 72 条径线重采样，保留至少 54 条对径有效的径线。最多 10 轮，圆心修正量 ≤ 0.001 px 时停止。该限值描述迭代步长。未收敛、越界或拟合失败的帧不进入轨迹拟合。查看 `02_SingleFOV/Run_*/Tables/SeedSummary.csv` 可核查逐层覆盖情况。

历史版本、实验验证及旧存档复算见主分支的 [完整流程](https://github.com/fengwy519-cell/YuanXinDu-test/tree/main/esf) 和 [开发日志](https://github.com/fengwy519-cell/YuanXinDu-test/blob/main/esf/DEVELOPMENT_LOG.md)。
