# 相机法全视场相对远心度测量使用指南

V0.9.4.2 图案质量复核版 · 融合计算基线 V0.8.5

目标是从一批相机离焦扫描图像得到实测点覆盖范围、二维相对远心度、最差点对和条件扩展不确定度。以下命令均在 MATLAB 仓库根目录执行。各段按顺序运行，保留工作区变量。程序会在关键环节等待人工检查。

图题、指标公式、示例和报告图注见 [实测图表与术语说明](FIGURE_GUIDE.md)。

## 桌面入口与完整重跑

在 MATLAB 将当前目录设为仓库根目录，运行下面一行。入口自动添加 measurement 路径，保留原有分步命令。

```matlab
session = run_telecentricity_measurement();
```

|菜单|输入和用途|
|---|---|
|1 新实验|选择原图文件夹，按顺序完成 01 至 04。只采一个场时止于 02|
|2 仅寻优|生成 01，在推荐方案处结束|
|3 单场解算|选择 center_quality.mat，保留 Studies，可继续融合|
|4 跨场融合|选择单场 results.mat，跳过 01、02|
|5 重新排名|选择 study_manifest.mat，可继续单场解算|
|6 补绘一致性图|选择 fusion.mat，更新该计算目录内同名图表，汇报快照保留原样|
|7 查看配置|选择上述寻优、单场或融合结果 MAT，在命令窗口查看参数和汇总，不重算|
|8 图案复核与逐帧分析|选择已确认的 fusion.mat，自动查找对应 results.mat。原图预览另需 TIFF|

**本轮完整复核**　选 1。按采集记录选择 90 页、330 页或自定义。Z 坐标按页面实际顺序填写，空格分隔，不输入冒号表达式。检查预检中的六个 X 位置、帧数、坐标方向和零位。90 页正序样例的零位是第 41–50 页。图像阈值、滤波和扫描增量需与原实验一致。全程默认在原图目录的 Results 下新建实验。

|检查环节|放行前核对|
|---|---|
|01|核对 FOV_Manifest.csv、02_Field_Quality.png 与推荐方案，无推荐时检查排除原因|
|02|核对 Summary.csv 和 Summary.png。基准为 80 次有效观测，含重叠点。检查 Tables 中异常记录|
|03 预览|桌面入口读取图像宽高，默认同一裁切、相对 Y 原点，模拟 5000 次。核对 Match_Map.png 与 Overlap_Consistency.png。基准配对数依次为 2、4、4、2、4|
|03 确认|仅在确认同名图案后继续。程序沿用已载入数据和参数，另建 Confirm 目录。断链或弱接缝不能通过此入口强制放行|
|04|核对测量结果、图案取舍、5 张中文 PNG 和基准的 64 个独立点、控制点 F2-P1 与 F6-P5。相同输入和设置下参考值为 1.1463 mrad，条件 U(k=2) 为 0.5951 mrad。数值变化时先查推荐参数、有效 Z、配对及种子|

Windows 自动打开阶段目录。其他平台或打开失败时按命令窗口路径查看。复核弹窗默认保留结果并退出；可从第 3 或第 4 项续算。返回值含 quality_file、results_file、preview_dir、fusion_dir、final_dir，未执行的阶段为空。高级门限、滤波初值或零位参考识别异常请使用下方分步接口。合成测试入口为 addpath('measurement') 后执行 test_measurement_entry，桌面交互须另行检查。

## 1　先判断从哪一步开始

|手上已有的资料|从这里开始|选择什么|
|---|---|---|
|新实验 TIFF|第 2 节|只含本轮扫描的文件夹|
|完整寻优结果|第 4 节|center_quality.mat，保留 Studies|
|旧扫描需要按完整圆规则重排|第 7 节|study_manifest.mat|
|单场解算完成，准备融合或重算不确定度|第 5 节|02_SingleFOV/Run_*/results.mat|
|交互复核、换点与重算|菜单 8|确认版 fusion.mat 及对应 results.mat，预览另需原始 TIFF|
|只补重合图|第 7 节|fusion.mat|

正式入口依次是 `optimize_threshold_folder → run_single_fov → run_field_fusion`。最后一个入口先预览，确认同名点后再运行一次。旧版 run_measurement、run_raw_measurement、run_cross_fov 和 run_fov_bias 无需手动串联。根目录仿真文档的相机参数不适用于这条实测流程。

## 2　准备新实验

### 2.1 环境与输入

使用有桌面界面的 MATLAB 和 Image Processing Toolbox。阈值预览需要图形界面。先在命令窗口确认路径，尤其注意电脑上同时存有冻结版和主分支的情况。

```matlab
addpath(fullfile(pwd,'measurement'))
ver
which optimize_threshold_folder -all
which run_single_fov -all
which run_field_fusion -all
```

每个 X 位置一个多页、单通道、原始 16 bit 灰度 TIFF，亮背景、暗圆图案。保留原始灰度。每个 Z 的连续帧放在一起，再按实际扫描顺序切换 Z。各场使用相同的 Z 序列与帧数。Z 坐标单位 mm，互不重复且必须恰有一个 0。当前默认门限要求至少 7 个有效 Z。

文件名由 `sprintf('X_%g.tif',x)` 生成，例如 `X_24.5.tif`、`X_-5.5.tif`。不要添加多余零、正号或其他后缀。只扫描所选目录本层，按 X 从大到小编号，自动覆盖 cfg.x_mm。重复实验分目录存放。错误扩展名可能被跳过，必须核对发现的文件清单。

### 2.2 配置与预检

以下是已用的 90 页样例。换实验先改 Z、帧数、像元尺寸、轴向和预期 X 位置。程序默认值实际是 330 页。

|采集方案|cfg.z_mm|cfg.nframe|每个文件页数|
|---|---|---:|---:|
|既有六场实验|−2 到 +2，步长 0.5|10|90|
|软件默认|−2.5 到 +2.5，步长 0.5|30|330|

```matlab
cfg = cfg_raw_measurement();
cfg.z_mm = -2:0.5:2;
cfg.nframe = 10;
cfg.pixel_um = 6.5;
cfg.R = diag([-1 1]);
expectedX = [24.5 14.5 4.5 -5.5 -15.5 -24.5]; % 按实际计划修改
folder = uigetdir(pwd,'选择本轮原始 TIFF 文件夹');
assert(~isequal(folder,0),'已取消');
[paths,x,cfg] = threshold_folder_files(folder,cfg);
disp(table(x(:),paths(:),'VariableNames',{'X_mm','File'}))
assert(isequal(x(:),sort(expectedX(:),'descend')),'文件与计划视场不一致');
iz = find(cfg.z_mm==0);
assert(isscalar(iz) && numel(unique(cfg.z_mm))==numel(cfg.z_mm));
disp((iz-1)*cfg.nframe+(1:cfg.nframe)) % Z=0 对应页码
```

90 页样例的零位应为第 41–50 页。若反向扫描，写成 `cfg.z_mm = 2:-0.5:-2`。页数正确仍可能顺序错误，请与采集记录核对。不同场若采用往返交替扫描，先在副本中统一各场 Z 块顺序。

- 示例假定 U 反向对应 X，V 同向对应 Y。跨场模块要求轴平行，不能直接输入任意旋转矩阵。改变光路或相机安装后应重新核实。
- 默认参考半径 `cfg.radius_um=[500 250]` 对应 A1、A2。更换标板或倍率后核对图像上的半径与像元尺寸，当前空间换算默认绝对倍率为 1。
- 保留完整 X 宽度。示例为 2048×2048 传感器裁成 2048×800。Y 原点设置见第 5 节。
- 默认输出到原图目录下的 Results。需要另存时在寻优前指定 `cfg.output_root` 为可写绝对路径。

## 3　统一提取各场圆心并选择参数

```matlab
a = optimize_threshold_folder(folder,cfg,-2000:500:2000);
assert(~isempty(a),'寻优已取消');
disp(a.output)
disp(a.best_candidate)
assert(~isempty(a.recommended_cfg),'无合格推荐，请先检查覆盖率');
qualityFile = fullfile(a.output,'center_quality.mat');
```

1. 在 视场、标定图案和页码控件中抽查两端场、中间场、近焦和大离焦页。确认拟合圆跟踪同一完整外圈，无邻圈串入。编号来自基准参数下 Z=0 的多帧投票，预览时固定。接受后正式扫描按接受的基准重新识别。
2. 「阈值算法」选 IsoData 或 Otsu 时同时比较两种自动法。固定阈值单独扫描。「中值滤波窗口」 为 1 时关闭滤波。「扫描增量 (DN)」 填 `-2000:500:2000` 或整数向量，扫描量叠加到当前偏置或固定阈值，自动包含零。自动法偏置基准为 0 时，上例有 18 组候选。
3. 点击 「应用设置」 启动全目录计算。「取消」或关闭窗口会取消。若基准下一个参考圆都没有，先改 cfg.threshold_method、cfg.threshold_offset_dn 或半径设置后再打开。
4. 对照 FOV_Manifest.csv 和 02_Field_Quality.png 检查边缘覆盖。01_Algorithm_Selection.png 用公共有效数据公平比较。center_quality.xlsx 中 Recommendation 看推荐，SelectedFOVs、SelectedPatterns 看推荐方案自身表现，SelectedExclusions、ComparisonExclusions、MotionQuality 查失败原因，Guide_CN 查字段。

默认初筛每 Z 至少 80% 帧、至少 7 个有效 Z、总覆盖率至少 75%，每个参考图案均需可用。公共比较要求全局至少 95%、每场至少 90% 的图案可比较。优先最差场重复性 SD90，再看其圆拟合 RMS90 及全局指标。无推荐时不要把排名第一直接当作正式参数。保留 study_manifest.mat 和 Studies 下所有 outer_study.mat，后续直接提取最优方案逐帧圆心。

## 4　单视场解算

```matlab
sc = cfg_single_fov();
% sc.export_plots = true; % 需要逐图案拟合图时打开
q = run_single_fov(qualityFile,sc); % 独立启动时将 qualityFile 换成 []
disp(q.single_fov)
disp(q.output)
resultFile = fullfile(q.output,'results.mat');
```

程序用同场同 Z 多图案估计共同运动，局部异常按 MAD 筛选，原始坐标参与均值和 OLS。跨 Z 留一预测只自动剔除满足条件的孤立内点。此入口没有清晰度曲线，使用全部有效 Z。角度按像元尺寸和轴向由中心位移斜率换算。

|核对位置|需要判断的内容|
|---|---|
|Summary.csv、Summary.png|逐场 detected 与 qualified，两个方向有无突然跳变，边缘点是否缺失|
|common_frames、common_z_count、review_patterns|共同运动及保留异常的数量。结合 Tables/zstats.csv 中 z_flag、fit_used、残差定位|
|Tables/frames.csv、patterns.csv|按 fov 和 id 查原始坐标、局部异常、保留帧和 qc_reason|
|U_pair_residual_k2_mrad|同场固定点对残差分量。有效 Z 不同、方向未定义或点数不足时会为空|

默认单轴最大帧 SD 0.10 px、拟合 RMS 0.25 px、残差型扩展分量 1 mrad。检查异常后再融合。单个 FOV 到此结束；多场的 q.relative 留空，不能取六个场内半差的最大值替代全场结果。

## 5　跨场融合，先检查再确认

至少需要两个不同 X 位置。独立启动时先恢复 resultFile，整轮只选择一次文件，避免确认时换错批次。

```matlab
% 已在第4节得到 resultFile 时跳过以下三行
[name,root] = uigetfile('results.mat','选择本轮 Run 目录内的 results.mat');
assert(~isequal(name,0),'已取消');
resultFile = fullfile(root,name);
```

```matlab
fc = cfg_field_fusion();
fc.confirmed = false;
fc.cross.sensor_size_px = [2048 2048]; % 原始传感器宽、高
% 若已确认 Fiji 从 Y=480 (零基) 裁切，且要恢复原传感器行坐标
% fc.cross.crop_y_start_px = 481;
preview = run_field_fusion(resultFile,fc);
disp(preview.edges)
disp(preview.output)
```

默认假定各场裁切起点和高度相同，未指定原始行时以裁切中心为相对 Y 零点。不同起点应按 FOV 顺序提供一基起始行向量。变更原点后不要将绝对 Y 与以前的相对 Y 直接比较。R、field_bounds_mm 从单场结果继承，直接修改 fc.cross 中这两项不会生效。

### 5.1 人工复核清单

|先看什么|核对标准|
|---|---|
|Match_Map.png、PairAudit.csv|按编号检查同类型、同物理位置，尤其防止周期错配。默认互为最近邻，容差 0.20 mm，歧义裕量 0.05 mm|
|Overlap_Z.png|同一接缝各对共同 Z 的去均值位移差是否相近。曲线弯曲或同步跳变时检查平台及原始轨迹|
|Overlap_Consistency.png 和同名 CSV|A/B 对照补偿后 X/Y，C 比较全部配对与排除本对估计偏置后的角度差，D 汇总各重叠区。0.5 mrad 红线只用于角度差矢量的半极差|
|Overlap.csv|逐接缝确认 n_fit 至少 2、shape_rel_xy 至多 0.5 mrad、max_support_shift_mrad 至多 0.5 mrad、usable 为真。最后一项数值比较共同 Z 和各自有效 Z 算出的角度差|
|Angle_Comparison.png|比较固定代表点集补偿前后的 X/Y 分布。接缝消失本身不足以证明补偿准确|

默认以 FOV3 为零偏置参考，缺少时取中间编号。按前场减后场取同名点平均角度差，求解相对偏置后从观测中减去。重复点优先保留边界余量大、拟合残差小的观测。匹配身份、裁切或门限改变时重新预览。

### 5.2 确认同一批匹配

仅在人工核对无误后执行。新一轮输出另建目录，后续读取 r.output。

```matlab
fc.confirmed = true;
r = run_field_fusion(resultFile,fc);
disp(r.output)
disp(r.final_output)
disp(r.summary)
if isfield(r,'report'), disp(r.report.summary); end
```

|status|操作|
|---|---|
|disconnected|查缺失视场、裁切坐标、空间匹配及共同有效 Z，无法跨断链给出全场值|
|check_edges|核对接缝数量、形状差、采样变化及重复分组冲突。人工确认无法绕过此项|
|review|预览时正常。已确认仍未就绪时核对匹配链、覆盖和代表点数|
|confirmed_candidate|ready 为真，可读取融合结果。另核对覆盖及测量不确定度预算|

### 5.3 异常配对复核

桌面入口不再询问原传感器尺寸、Y 起点及模拟次数。默认各场等高且相同裁切，已有首行元数据仍沿用。特殊裁切使用第 5 节分步接口。5000 次为 cfg_field_fusion 默认值。

若融合未通过，菜单 4 选择本轮 results.mat 即可重试。原 Preview 目录下 PairAudit.csv 给出每一对单独退出偏置估计后的剩余数量 omit_n、半极差 omit_shape_mrad 及该局部检查结果 omit_gate_ok。试算不能证明某个点有错。用 fov_a、id_a、fov_b、id_b 对照空间匹配图、逐 Z 曲线和单场 Tables。编号随数据变化，禁止跨轮照搬。若为空间错配，应纠正配对后再处理。

每轮最多人工排除一对，默认取消。仅排除偏置贡献时仍保留原去重代表点，须复核该代表点可靠。两侧均有独立异常证据时才同时排除物理点，复核覆盖范围。填入依据后重新生成预览，原门限不变。若仍失败，停止并复核或复测。新预览顶层 PairAudit.csv 的 original_support、excluded、exclude_point、reason 记录决策，sufficient 表示最终参与偏置估计。Matching 保留原始配对。通过后工作簿增加配对排除记录页，条件不确定度以本轮筛选结果固定为前提。

## 6　取结果与汇报

先查 FusionSummary.csv。连通且去重后至少两点才生成报告。仅在 ready 为真时使用 relative_xy_mrad。未确认时 corrected_rel_xy 只供预览。可用同次输出的下列文件汇报和追溯。

|文件|主要用途|
|---|---|
|Measurement.csv|测量点数、中心坐标包络、平均倾角、X/Y半差、二维主结果及条件不确定度|
|FieldResult.png|去均值 X/Y 分布、矢量图及红框最差点对。误差棒是去均值后的单点分量|
|WorstPair.csv、FieldPoints.csv|核对两个控制点的 fov、id、位置与校正角度，在单场 Tables 里回查|
|Sensitivity.csv|删除单个配对对偏置估计的贡献后，全场主结果的变化|
|fusion.mat|保存 r，含已生成的 r.report 及模拟半差样本。偏置明细目录见 r.bias_output|

**计算口径**　二维主结果为所有校正角度矢量两两距离最大值的一半。X、Y 的极值可能来自不同点对，不能直接将两个分量半差合成。测量范围是实际采样点中心包络，不代表包络内每个位置都已验证。

**不确定度**　程序按各点实际有效 Z 及拟合残差传播扰动，同场同 Z 共享随机乘子。每轮传播偏置并重选最差点对，默认 5000 轮，种子 519。u_cond_mrad 为模拟标准差，U_cond_k2_mrad 为其两倍。u_fixed_mrad 仅作固定点对对照。same_pair_fraction 表示最差点对保持比例。max_omit_shift_mrad 是删一敏感性，勿再与条件分量平方相加。

**报告示例**　既有六场实验在 64 个独立位置测得二维相对远心度 1.1463 mrad，条件扩展不确定度 0.5951 mrad（k=2）。此例仅用于识别字段。complete_budget=false 时尚需评价标定、重复装夹、跨 Z 相关运动和未识别系统偏差。ready 只表示融合条件通过。

## 7　断点续算和常见问题

|变化或症状|处理|
|---|---|
|只需重新评价已有完整圆候选，或旧版部分圆数据需重排|运行 `a=rank_center_quality();`，选 study_manifest.mat。旧弧段记录会被过滤。再执行 `qualityFile=fullfile(a.output,'center_quality.mat');` 和第 4 节|
|扫描范围外的新阈值、去噪、参考识别、像元尺寸、Z顺序或页分组改变|回第 2 节重新核对并扫描原始 TIFF|
|只改单场统计筛选|保留原有寻优输出，按第 4 节重算并重新融合|
|只改匹配门限、偏置参考场或模拟轮数|从同一 results.mat 进入第 5 节。修改 fc.cross、fc.bias.reference_fov 或 fc.draws|
|只补一致性图|运行 `pairs=plot_overlap_consistency();`，选择 fusion.mat。V0.8.4 需同目录同批 cross_fov.mat|
|找不到 outer_study.mat|检查 center_quality.mat 中 a.study_paths 和清单。保留清单同级的 Studies/FOV子目录/outer_study.mat，程序按本地路径重定位。已有 results.mat 可直接融合|
|跨场角度突变且单场残差小|检查重叠同名点及逐 Z 差值。线性横移可进入斜率而几乎不产生残差，建议反序复测|

### 实际目录与归档

每次原图寻优在 Results 或 cfg.output_root 下新建一个实验目录。顺序为时间戳_outer_optimization_范围。一次扫描对应一个项目，重排和下游重算在项目内分开保存。

|项目子目录|内容|
|---|---|
|01_ImageOptimization|center_quality.mat、study_manifest.mat、Studies、排名表与寻优图，重排另建 ReRank_*|
|02_SingleFOV/Run_时间戳|results.mat、Summary.csv、Summary.png、Tables，以及可选的各图案拟合图|
|03_FieldFusion/Preview_时间戳|首次匹配和融合预览，包括 Matching 与 Bias 明细子目录|
|03_FieldFusion/Confirm_时间戳|请求确认后的计算记录。看 ready 判断是否通过，目录名只表示请求|
|04_FinalResults/Confirm_同一时间戳|仅 ready 为真时生成的汇报快照。01_测量结果汇总.xlsx 包含测量结果、最大角度差点对、各点倾角、重叠区域一致性和视场偏置。默认另存四张编号中文报告图，fc.plots=false 时只生成工作簿|

r.output 指向本轮计算目录，r.final_output 指向汇报快照，无快照时为空。Matching 下有 cross_fov.mat 和原始空间匹配明细，Bias 下有 bias_correction.mat 和偏置明细。以计算目录顶层的 FusionSummary.csv、Overlap.csv、Measurement.csv 为准。fusion.mat 中保留采集、单场和融合配置，source_dir 记录单场来源。补绘单张图不会刷新汇报快照。

迁移时整体复制实验目录，保留内部相对结构，使用新路径重新选择 MAT 文件。绝对路径字段仅代表生成时的位置。标准 Studies 路径按本地清单目录重建，若本地清单存在但缺少相应文件则停止，防止回读原电脑另一轮数据。已有 results.mat 可以单独迁移，选文件进入融合，避免直接传入仍含旧 output 的结构体。旧版独立输入按所在目录就近建立后续阶段，保留旧数据。测试入口为 test_measurement_layout、test_single_fov、test_field_fusion。

## 8　中文图表和字体

更新时包含 measurement_plot_style.m、export_measurement_png.m 和 measurement_status_cn.m。默认输出白底 180 dpi PNG。若中文显示方框，先用 listfonts 检查微软雅黑、苹方或 Noto Sans CJK SC，安装后重启 MATLAB。未改全局绘图偏好。CSV、MAT、程序状态码及文件名沿用原名。

- 汇报优先选 FieldResult.png、Overlap_Consistency.png、Match_Map.png。红框对应二维最大差点对，误差棒是各点的分量，标题中 U 才是全场条件扩展分量。
- 排查时用 Summary.png 分开查看未补偿 X、Y 和各场半差，再用 Overlap_Z.png 查看各图案运动轨迹。可选逐图案拟合图仅在 sc.export_plots=true 时生成。
- 旧图不会自动刷新。重新运行相应阶段生成中文图；单独补一致性图会更新原目录的同名 PNG 和 CSV。


## V0.9.3.2 同 Z 圆心公共位移

旧扫描选择入口 5，打开 01_ImageOptimization/study_manifest.mat，保留同级 Studies。新结果写入 ReRank_*。旧灰度配准标记自动忽略。后续从新目录的 center_quality.mat 开始，直接加载旧 results.mat 会沿用旧选参。

同一视场、同一 Z 内，先分别减去各图案各候选的帧间中位坐标，再对入围候选取中位数。评价某图案时，按 X、Y 分别取其他图案位移的中位数，各候选共用这份估计。每帧至少 4 个公共图案（各自达到该 Z 帧数要求），留出被评图案后仍有至少 3 个参考。任一帧不足则整组 Z 用原始重复性，保留有效圆心。补偿仅用于重复性统计，不改跨 Z 斜率拟合输入。

motion_quality.csv 的 motion_valid_frames 现统计有足够参考的帧数，compensation_used 为整组实际补偿标记。selected_patterns.csv 对照 raw_SD_px 与 repeat_SD_px，lost_motion_frames 为兼容列，恒为零。几何覆盖、公共帧及有效 Z 门限仍生效。新旧版本的运动统计不可直接比较。

## 确认融合后的图案追溯

04_FinalResults 下的 06_主光线倾角与图案取舍.png 上半图标重合配对编号，下半图按视场标本地编号。实心圆为最终采用，空心圆为重合去重。红框为决定二维最大角度差的点对。02 和 06 的参考箭头与数据箭头使用同一图内的统一比例，箭头从标定位置指向相对全场均值的角度偏差方向。

工作簿“图案取舍”按 fov、id 定位。in_result 为最终代表，bias_used 为参与偏置估计，max_pair 为最大差点对。两侧均可参与估计，但每个物理点只留一个代表。检查 clearance_mm、rms_u/v、nz 和 reason 后再决定是否复核。未进入零位参考图案集的轮廓无法在此显示。

V0.9.3.2 已有确认结果可运行 addpath('measurement') 后执行 A=plot_field_selection(); 选择 03_FieldFusion 确认目录的 fusion.mat。在原 MAT 同级生成 FieldSelection.png 和 PatternSelection.csv，不更改旧汇报包。

## V0.9.3.4 图案复核与远心度重算

在项目根目录运行 `run_telecentricity_measurement`，选 8 并打开 03_FieldFusion/Confirm_*/fusion.mat。也可运行 `addpath('measurement'); review_field_patterns()`。支持从已通过核验的 Review_* 继续复核。保留对应的 02_SingleFOV/Run_*/results.mat。若文件迁移，可手动选择。预览使用原始 X_坐标.tif，按实际采集顺序索引。可用“定位原图”指定整批目录。缺图时仍可查看已有测量记录和试算。

1. 点全场分布图选择物理位置，点下方当前视场的图案或右侧列表选择具体 FOV-P。最大差点 A/B 跳转至最近一次计算的两个端点。“切换重合观测”只切换查看对象。
2. 切换 Z 和帧查看原始裁片、二值图和外圆。先用原配置处理完整图像，再截取相同区域。绿色为重算外圆，橙色为圆心。原记录识别成功的帧还会校验圆心与残差。如有不符先检查路径。帧统计标记、该 Z 是否用于斜率拟合分别列出。
3. “采用该观测”控制最终点集。取消当前代表会移除该物理位置，勾选另一侧则替换代表。单场不合格、超范围及先前按配对整体排除的点不可强行启用。偏置估计单独控制，勾选退出会停用所有涉及该观测的有效配对。如怀疑该观测本身错误，需同时检查两个选项。不能仅因倾角较大而排除。记录原因时会保存当时查看的 Z 和帧。
4. 点击“试算远心度与 U”。重算偏置、最大差点对、场均值及条件扩展不确定度。原有质量门限和模拟参数不变，未通过融合核验不能另存。选点后顶部显示“待试算”，全场图保留已计算的点对，下方局部图与列表表示待试算选择。试算通过后显示“复核前”和“复核后（试算）”。可恢复原始选点。
5. “确认并另存结果”新建 03_FieldFusion/Review_* 和 04_FinalResults/Review_*，保留原结果。复核记录见 PatternReview.csv 和工作簿“人工复核记录”“复核前结果”。Matching 子目录记录选点前的空间匹配，以 PatternSelection.csv 和最终汇报包核查实际选点。去掉边缘点可能缩小测量范围，报告应核对点数和坐标范围；条件不确定度未包含人工选点引入的模型选择风险。

### V0.9.3.5 原图自动定位

复核窗口打开时自动查找原图，默认目录结构下优先使用本项目 Results 同级的 X_坐标.tif。新版 results.mat 也保存各场原图路径，旧项目可从 FOV_Manifest.csv 或 outer_study.mat 恢复。原图单独迁移后可点击“定位原图”选择目录，或调用 `review_field_patterns(fusionFile,resultsFile,rawFolder)`。悬停在原图下方的帧说明可查看路径。

## V0.9.4.2 从全场最大角度差追溯至单帧

更新后关闭旧复核窗口，在仓库根目录运行以下命令。选择通过核验的 Confirm_* 或 Review_* 目录下的 fusion.mat。窗口继续使用该轮单视场 results.mat，无需重新寻优。没有 TIFF 时仍可查看保存的数值和图线。

```matlab
clear functions
addpath('measurement')
review_field_patterns()
```

1. **全视场复核**。点击“最大差点 A/B”、全场图、局部图或列表定位 FOV-P。重合区可切换两侧，切换查看对象不改变选点。三个页签共用右侧原图、二值图、Z 和帧号。
2. **圆心轨迹与不确定度**。上排显示 U、V 相对位移，分别以纳入拟合的各 Z 均值的中位数为零点。下排灰线、蓝线分别对应跨 Z 筛选前后的残差，两者都已完成帧筛选。红叉表示未拟合的可用均值，橙圈表示标记后仍保留的 Z。无可用均值的位置不虚构坐标。点击任一子图的 Z 位置进入该组详情。
3. **逐帧定位**。选择“全部 Z 散点”查看统一比例的 ΔU-ΔV 分布。11 个 Z 排成 3 行 4 列，超过 12 个可翻页。子图标题为 Z、保留帧数和总帧数。点击散点联动详情和图像，也可选择“当前 Z 详情”。详情内点击散点、帧号曲线或表格行定位对应页。识别失败的帧没有有效坐标，可从表格查看。图按 Z 递增排列，页码始终按采集顺序计算。
4. **比较公共运动**。原始坐标和扣除公共运动后的坐标分别减去各自同 Z 中位数。使用单场筛选记录中的 du_px、dv_px，缺少联合估计时补偿坐标留空。图中的共同跳动标志可以和局部异常同时出现。切换显示不改变统计、拟合或保存结果。上方 SD 取保留帧原始 U、V 坐标的标准差。
5. **区分保留和拟合**。逐帧表“保留”对应 stat_keep。整组有效帧不足、超出拟合窗口或跨 Z 筛选排除时，部分帧可保留但不参与斜率计算。“用于拟合”要求识别有效、帧保留且该 Z 的 fit_used 为真。是否被全场采用仍看全视场复核页。没有新增手动删帧、删 Z 的操作。

### 怎样读不确定度对照

|显示项|取值与含义|
|---|---|
|外圆拟合 RMS (px)|单帧轮廓残差。逐帧曲线来自保存记录，右侧图像预览按原配置重新提取|
|同 Z 最大 SD (U, V) (px)|实际纳入拟合的各 Z 组中，按方向分别取帧间标准差最大值|
|圆心轨迹线性拟合 RMS (U, V) (px)|每个有效 Z 的平均圆心到拟合直线的坐标残差均方根|
|单点标准不确定度 (X, Y) (mrad)|对照同一图案的帧间重复性传播值与单场斜率残差估计。前者直接取 u_frame_x/y_mrad，后者取 U_x/y_residual 除以 2，均按 k=1 显示，不独立相加|

窗口顶部仍显示全视场相对远心度和条件扩展不确定度 (k=2)。单点对照不能直接解释某一图案对全场不确定度的贡献。若偏差来自个别帧，先核对该帧的原图、圆周及状态。若同一 Z 的多图案同时变化，再检查公共运动和平台状态。

维护测试可在添加 measurement 路径后依次运行 test_single_fov、test_review_pattern_frame、test_pattern_quality_views 和 test_field_fusion。实测核验时选取一个已知异常帧，对照 02 的 Tables/frames.csv 和 zstats.csv，检查状态、页码及外圆。只切换显示不应激活另存按钮。
