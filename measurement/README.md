# 实测模块 V0.3（初始实现）
MATLAB + Image Processing Toolbox。可选 edge 依赖原 solve 及其工具箱。默认暗图案灰度质心，PSF 模板不接入。原模块未改动。

在仓库根目录运行：
```matlab
addpath('measurement')
c=cfg_measurement();
r=run_measurement('D:\\data',c);
```
文件名 X_24.5.tif、X_14.5.tif、X_4.5.tif、X_-5.5.tif、X_-15.5.tif、X_-24.5.tif。每个文件90页16位灰度，按 Z 从 -2 到 +2，每位置连续10帧；反向采集请修改 c.z_mm。可用 c.x_mm 选择单个 FOV。c.review=true 可交互排除误检；默认保存参考图。c.R 是像素方向到台坐标的正交变换，必须实测确认，默认单位阵只是暂定。c.field_bounds_mm 可指定需求范围。检测默认 A1/A2，倍率绝对值假定1。

算法：参考帧平均、暗连通域填孔、圆形度和半径筛选、固定圆形积分孔径、外围背景平面拟合、带符号背景扣除灰度权重（避免截断噪声偏差）、逐帧QC、逐Z均值、等权线性拟合、全局倾角矢量及最大点对半差。可选 edge 调用原 fit_feature_center，尚未验证其16位阈值适用性。默认不自动剔除统计离群点，保留原始帧及失败原因。默认要求每Z至少8帧、全部9个Z有效；阈值是初始工程设置。

输出独立结果目录：MAT、CSV、Excel、参考标注、分量散点和矢量图。随机拟合标准误仅为传感器坐标下的残差估计，不是完整测量不确定度。当前全局结果包含重叠重复观测，未做跨FOV匹配、合并或校正（V0.4）；几何覆盖仅为传感器包络，不代表有效光学覆盖。禁止据此自动验收。固定ROI可能受邻近图案、背景梯度、饱和、非对称PSF影响，需实测核验。未提供实测数据。

运行 `test_measurement` 生成两组16位合成栈并检查已知倾角及全局半差；测试脚本已提供，提交时未在 MATLAB 中执行。

## V0.3.1 边缘图案识别
检测与测量分离：不再因外围 ROI 超出图像而排除完整 A1/A2；排除与边界连通的连通域，以及明显非圆形或缺损的轮廓。标注图绿色表示几何积分区域完整，黄色表示完整图案已识别但测量窗口可能不满足条件（并非最终 QC）。灰度质心允许外围背景环被裁剪，但要求固定积分圆完整、背景采样充分且平面拟合条件良好。积分圆越界的图案仍会出现在检测图和结果中，逐帧标记 integration_aperture_boundary，不能纳入远心度结果。可选 edge 仍要求完整矩形 ROI。轮廓筛选不能保证发现所有内部遮挡，须核验实测图。新增 test_edge_patterns 可单独测试；未在 MATLAB 执行。

## V0.3.2 质心核验
三个独立开关：export_annotated_stack（默认 false，RGB8 显示副本，原始16位不变）、export_fit_plots（默认 true）、export_centroid_trajectory（默认 true）。每个 FOV 子目录输出对应文件。Stack 页序与输入一致，红十字为通过逐帧 QC 的实际质心（显示取整，精确值见 Frames），绿虚线为固定质心积分圆（edge 模式仅示意），黄叉为失败点。拟合图使用传感器 u/v 坐标，标题显示全局 X/Y 倾角；误差棒为帧间标准差。轨迹图以 Z=0 均值为原点，缺失时使用首个有效均值并标明。人工删除后保留原始编号。经典 TIFF 超过约3.8GB 未压缩预算时拒绝导出。未在 MATLAB 执行验证。

## V0.3.3 多算法实测对比
```matlab
addpath('measurement'); c=cfg_measurement();
c.x_mm=4.5; c.method='compare'; c.export_annotated_stack=true;
r=run_measurement('D:\\data',c);
```
默认依次运行 centroid（原灰度质心）、binary（二值填孔外轮廓质心）、outer（外圆径向梯度亚像素圆拟合）、edge（旧多圆法）及灰度积分外扩12/15/18/22 px。所有算法使用首次检测的同一图案和ID；逐方法独立QC，不自动切换或选择赢家。可通过 c.compare_methods、c.compare_margins_px 控制算法列表及敏感性扫描。单独运行时 method 可设 binary 或 outer；centroid_margin_px 可设置固定外扩量。外圆拟合使用自由半径、鲁棒剔除及角覆盖门限，不要求Optimization Toolbox；旧edge仍需该工具箱并保留实验性16bit适配。各算法顺序独立读取原栈，非并行执行。
输出 algorithm_comparison.xlsx、逐帧CSV、不同算法同点倾角差、全有效点及共同有效点的相对远心度、逐点Z轨迹对比图。可选同帧彩色标注TIFF：红=灰度、青=二值、黄=外圆、紫=多圆，不同长度的十字端点便于区分，中心显示取整，真实亚像素坐标见CSV。各算法结果独立存放在原有运行输出目录，comparison.mat记录路径。较小积分半径可能截断大离焦信号，仅用于敏感性分析。无真值不能以低残差断言准确度。新增 test_center_algorithms 合成测试，未在MATLAB执行。PSF模板不接入。跨FOV去重及完整不确定度仍待开发。

## V0.3.4 结果目录管理
默认在原始数据目录下的 Results 中创建 yyyyMMdd_HHmmss_算法_视场范围[_样品名]，例如 20261210_172100_compare_X+4.5mm_sample01；多视场使用 6FOV 等数量标记。重名追加 _01、_02，不覆盖已有结果。cfg.output_root 可设自定义输出根路径（建议绝对路径），cfg.run_label 可设样品编号。results.output 为本次总目录。多算法对比仅创建一个总目录，各算法独立结果归入 Methods/centroid、Methods/binary、Methods/outer、Methods/edge、Methods/gray_12px 等。总目录保留 Excel、CSV、MAT；FOVs/FOV_01_X+24.5mm 等按实际相机坐标命名，含识别图、对比图子目录 Pattern_Comparison、可选 Annotated_Comparison.tif。单算法运行的 FOVs 子目录含 Pattern_Detection.png、可选 Annotated_Stack.tif 以及 Pattern_Diagnostics。原有导出选项保持不变；对比模式子算法继续仅保存MAT和汇总图，表格集中在总目录。coverage 新增 stage_x_mm。旧结果不移动、不删除。test_output_layout 为新增路径测试脚本，未在 MATLAB 执行。

## V0.3.5 已二值化 TIFF 实测模式
```matlab
addpath('measurement'); cfg=cfg_measurement(); cfg.x_mm=4.5;
cfg.input_mode='mask'; cfg.mask_polarity='dark';
cfg.method='compare'; cfg.compare_methods={'binary','outer'}; cfg.compare_margins_px=[];
cfg.export_annotated_stack=true; cfg.run_label='ImageJ_binary';
results=run_measurement([],cfg);
``
选择二值化后的 X_4.5.tif 所在文件夹。支持1/8/16位双值灰度TIFF；极性按实际存储像素而非LUT，图案为高值时改 bright。参考图由Z=0十帧前景投票生成。两个算法共用填孔、边界排除和连通域匹配；binary计算填孔区域几何质心，outer使用0.5等值线轮廓进行自由半径鲁棒圆拟合，不再使用灰度梯度搜索。默认允许每帧半径为参考半径的0.55–1.45倍，输出 radius_px 和 circle_rms_px；半径可变但同一帧圆形度、边界及中心偏移仍需满足QC。差异表以binary为基准（无centroid时使用首个算法）。标注青=二值质心、黄=外圆拟合。原灰度处理保留。二值化量化和阈值变化可能引入随Z的系统偏差，低残差不代表准确度。新增 test_mask_center，未在MATLAB执行。

## V0.3.6 5 mrad 工程配置与跨 FOV 数据接口
默认 spec_mrad=5、target_U_mrad=1.25、max_resid_px=0.25、max_frame_sd_px=0.10、min_z=9、min_frames=8。帧间标准差门限在单 Pattern QC 中执行：参与拟合的各 Z 两方向 SD 均须达标；保留原始帧、Z统计及拟合结果以便复核。max_sd_u/v 输出至 Patterns。此门限和 target_U_mrad 不等于完整不确定度验收。mask_polarity 默认 bright（已确认的 ImageJ 工作流；灰度模式不受影响）。
新增 sensor_size_px=[2048 2048]（宽高）、crop_y_start_px（原图1-based首行，标量或每FOV数组；未知留空）、same_y_crop_confirmed（仅相同Y裁切时设true）、match_tol_mm=0.20（后续匹配初值）。coverage 新增实际图像宽高和裁切起始行；已知起始行时全局坐标和几何包络恢复至原始传感器中心。未知时暂以裁切图中心为参考，不能声称绝对Y坐标准确。当前默认R单位阵，需实测确认坐标方向。旧MAT保存 detected、frames、zstats、patterns、coverage，可直接重算工程QC并作为跨FOV输入；多算法MAT的runs中保存各方法独立数据。V0.4匹配/一致性/去重规划见 CROSS_FOV_PLAN.md。本次未执行MATLAB验证。

## V0.4 跨 FOV 分析初版
相机负向移动时图案向左：跨FOV默认 R=diag([-1,1])，Y沿V约定；相同Y裁切以裁切中心为相对原点，未知绝对Y。单视场旧配置不改，跨FOV从原始局部参考中心及逐Z统计重新计算坐标/斜率和5mrad工程QC。单个MAT须含至少两个FOV，支持旧results.mat及comparison.mat（默认选择outer）。无需TIFF。
```matlab
addpath('measurement'); c=cfg_cross_fov();
r=run_cross_fov([],c); winopen(r.output);
```
选择已有多FOV MAT，输出同目录 CrossFOV_outer_时间；先核验 Match_Map.png 和 Edges、Candidates、Matches。0.20mm匹配容差、0.05mm歧义裕量是初始值，依赖平台位置先验，无整数周期搜索或自动配准。每个相邻视场至少2个共同有效匹配作为初始连通性诊断；未确认时去重结果仅候选。明确核验后可设 c.accept_matches=true 再执行。按QC、边界净距和RMS选择代表观测，保留全部原始观测、来源及匹配记录；不对角度偏置做校正。PairZStats 给出重复点逐Z中心差及残差；diff_U 为两次观测完整差值斜率的残差型k=2分量，不是全局半差或完整不确定度。原始及去重结果均报告X/Y/二维半差和最差去重点对。若缺全6FOV，仅为局部结果；不存在完整计量验收。新增 test_cross_fov 合成测试，未在MATLAB执行。

## V0.5 Overlap 相对分布与候选偏置校正
```matlab
addpath('measurement'); bc=cfg_fov_bias();
bias_results=run_fov_bias([],bc); winopen(bias_results.output);
% 或 run_fov_bias(cross_results,bc)
``
直接读V0.4 cross_fov.mat（变量r），不读TIFF、不改QC。使用双方QC合格的同一批匹配点，分别算各自X/Y/二维相对远心度、点对差值的半极差(shape_rel)及去均值残差；单匹配点相对分布为NaN。默认shape_rel_xy<=0.5mrad且至少2点仅作为初始诊断门限。输出逐点留一预测残差（单点不可算），用于检查偏置模型。以FOV3为参考（不存在则取中间编号），等权逐匹配观测联合最小二乘估计二维常量偏置，连通不足不生成全局校正。固定V0.4去重点集比较校正前后，不修改原始数据；绝对偏置不可辨识。单点边仍输出候选偏置但标记低可信度。默认空间匹配未人工确认；核验后bc.matches_confirmed=true。输出bias_correction.xlsx、各CSV、MAT、校正前后曲线、overlap相对分布及逐边去均值曲线。边偏置经验协方差=匹配点差值样本协方差/点数，假设边独立，单点边协方差未知NaN并向经过该边的FOV/最差点对传播；仅为偏置散布诊断，不包含共同系统偏差、点自身误差、共享FOV相关性、极值选择、标定等，不得视作完整不确定度。所有结果均为候选，禁止自动验收。test_fov_bias覆盖已知偏置、单点和断链，未在MATLAB执行。

## V0.6.1 原图自动二值化、焦点与异常管理
```matlab
addpath('measurement'); c=cfg_raw_measurement(); c.x_mm=4.5;
% 老数据：c.z_mm=-2:.5:2; c.nframe=10;
results=run_raw_measurement([],c); winopen(results.output);
``
默认11个Z（±2.5mm、0.5mm间隔）、30帧；必须与真实页序一致。读取原16位黑pattern亮背景，3×3中值滤波（size=1关闭）、经典迭代intermeans（isodata，非ImageJ Default逐位复现）或Otsu。逐帧阈值和前景比例记录，输出8bit白pattern黑背景TIFF及每Z原图/去噪/二值预览；不缩放、不形态学修补。复用outer/binary定位，单次运行选一个算法。原始灰度图不改。焦点评价在已识别pattern固定ROI上使用归一化梯度能量、每Z帧中位数、内点三点抛物线插值（边界或非明确内峰不自动选择焦窗）。输出焦点表、曲线和分布图。Z=0参考检测仍可能漏掉严重失焦图案；焦点未必等于物理像面，不做插值重采样。最终以可靠局部焦点选最近9个实际采样位置，至少7个有效；无可靠焦点保留全部Z。帧间MAD成对剔除（3.5倍、0.05px绝对下限、最多20%，超量整组标记无效）；跨Z使用留一预测误差识别孤立异常（3.5倍预测标准误、0.10px下限、最大候选须为第二候选1.5倍），最多自动剔除一个内点，端点只标记。最终OLS，保留原均值、前后残差、标记和使用掩码。无独立跨度门限，动态残差U(k=2)<=1mrad、RMS<=.25px、SD<=.10px。残差U不是完整不确定度。旧MAT可用 refine_measurement([],cfg_refine_measurement())，无原图则无焦窗；新MAT可直接接run_cross_fov，尊重fit_used及实际min_frames，默认min_z=7。V0.5流程不变。新增test_refine_measurement，未在MATLAB执行。焦点算法和二值化阈值待实测确认。

## V0.6.2 Fiji 核验与输出目录整理
修复 estimate_pattern_focus 对 imgaussfilt 参数的兼容问题，改用 fspecial 5×5 sigma=0.7 核与 imfilter replicate；焦点评价逻辑不变。run_raw_measurement 默认在每个 FOV 子目录保存 Denoised.tif (原16bit)、Binary.tif (8bit, foreground=255)、Recognition.tif (RGB8，二值背景及真实拟合/等效半径、中心、QC颜色)、Pattern_Detection.png、Frame_Index.csv、Focus_Curves.png 和 Fits/。每个 stack 完全保持输入页序，页号=(Z序号-1)*nframe+帧序号。绿色=最终采用，橙色=统计异常帧，蓝色=几何通过但未被最终采用（含Z/Pattern QC），黄色叉=几何失败。中心显示取整，精确坐标见 Tables/frames.csv；binary 圆为等效半径不是原轮廓。原始图像不复制、不修改。根目录直接保存最终 results.mat、refined.xlsx、Focus_Map.png；Tables集中CSV；不再产生嵌套Measurement/Refined目录。_Working只在全部导出成功后清除，失败保留以便排查。可关闭 export_denoised_stack / export_recognition_stack；旧 export_annotated_stack 在raw流程等同启用新识别stack；live_preview=true 每Z中间帧显示MATLAB原图/去噪/二值预览（非Fiji实时流）。经典TIFF大小超限时提前报错。Fiji中 Plugins > Macros > Run... 选择 measurement/fiji_review.ijm，选FOV目录，或手动打开三个stack后 Analyze > Tools > Synchronize Windows，选择对应窗口，启用Sync z-Slices；不需要MATLAB-Java集成。Fiji负责交互核验，MATLAB计算不变。独立 refine_measurement 旧入口保持不变。未在MATLAB/Fiji运行验证。

## V0.6.3 二值化与中心定位专项
默认关闭中值滤波（denoise_median_size=1），Denoised.tif默认不输出；若开启3×3滤波且希望保存，需要同时设export_denoised_stack=true。自动阈值支持isodata/otsu，新增fixed（原始16bit DN）及threshold_offset_dn（自动阈值加性DN偏置，固定模式忽略）。IsoData默认256级直方图，支持1024/4096/65536作为对照，Otsu仍使用graythresh。阈值记录含基础和实际DN。不自动选择最优阈值。
```matlab
cfg=cfg_raw_measurement(); cfg.x_mm=4.5; cfg.z_mm=-2:.5:2; cfg.nframe=10;
cfg=threshold_lab([],cfg); % 选择单个原始TIFF，拖动/编辑阈值，Use settings返回配置
r=threshold_study([],cfg,[],[-2000 -1000 -500 0 500 1000 2000]); % 单FOV，所有固定参考Pattern；可传ID数组
results=run_raw_measurement([],cfg);
``
交互窗口始终在整帧上计算阈值，局部ROI只是显示；固定参考ID与生产Z=0投票一致。绿十字/圆=outer，红十字=binary。可切换帧、Pattern、阈值法、DN偏置/固定值、IsoData直方图、去噪。标准MATLAB slider在回调时刷新（非连续视频）。研究模块固定基准Pattern和基准阈值，逐帧对比两种中心估计；默认扫描相对当前配置的DN偏置，并对比另一种自动方法。比较同一算法不同阈值时，delta_theta_common基于与基准共同有效帧、相同Z的OLS，至少80%共同帧及cfg.refine.min_z；独立结果也保留。研究不执行MAD、Z剔除和焦窗选择，避免混淆阈值敏感性与QC。不能以最小RMS或中心稳定性证明准确度，建议选多个代表FOV及独立验证。输出threshold_study.xlsx、逐Pattern曲线、MAT及CSV；未在MATLAB执行验证。

## V0.6.4 阈值稳定区间自动排名
```matlab
a=rank_threshold_study(study); % 或 rank_threshold_study([]) 选旧 threshold_study.mat
winopen(a.output);
if ~isempty(a.recommended_cfg), cfg=a.recommended_cfg; end
``
不重新读图。按相同阈值算法、中心算法和固定Pattern ID，寻找中心偏置及其±step_dn三个已测未截断阈值；默认step_dn为扫描最小相邻间距，亦可传struct('step_dn',1000)等。对每个Pattern以三方案共同有效帧及共同Z拟合，比较中心阈值与两邻值的最大二维倾角变化，避免以基准自身零差值选参。默认至少80%帧/Z、min_z沿用专项配置、共同有效帧总体比例≥75%、局部倾角变化≤0.10mrad、三阈值中最坏RMS/SD/残差型U沿用refine门限；所有测试Pattern均通过才qualified。排名依次资格、通过率、最坏倾角敏感性、共同覆盖、RMS、SD。不同候选共同支持可能不同，需查覆盖字段；不进行MAD、异常Z及焦窗，不能以低残差证明准确度。输出Ranking和PatternDetails，configured_DN为最终cfg偏置（fixed时为绝对阈值）。无合格方案时recommended_cfg为空，不自动放宽。只评价扫描内的局部区间及所选Pattern/FOV，建议独立视场验证。test_rank_threshold_study未在MATLAB运行。

## V0.6.5 Excel 中文字段说明
threshold_study.xlsx 自动新增 Summary_CN / ZStats_CN / Variants_CN，ranking.xlsx 自动新增 Ranking_CN / PatternDetails_CN / Criteria_CN（实际运行门限）。原英文数据表字段不改。旧Excel无需重算：
```matlab
write_threshold_cn_guide(fullfile(study.output,'threshold_study.xlsx'),'study');
write_threshold_cn_guide(fullfile(ranking.output,'ranking.xlsx'),'ranking',ranking.options);
% 或 write_threshold_cn_guide() 弹窗选择标准命名的Excel；排名门限从同目录ranking.mat读取。
``
请先关闭Excel文件。无ranking.mat且未提供opt时不生成Criteria_CN，避免将默认值误认为实际门限。中文源码以UTF-8保存，旧MATLAB如出现乱码需确认源码编码。此版本仅新增说明，不改变排名或QC逻辑。未在MATLAB运行验证。

## V0.6.6 不确定度导向的自动选参（推荐新入口）
```matlab
a=rank_threshold_uncertainty(study); % 或 [] 选择历史 threshold_study.mat
winopen(a.output);
if ~isempty(a.recommended_cfg), cfg=a.recommended_cfg; end
% 多FOV：a=rank_threshold_uncertainty({study1,study2,study3});
``
仅用既有逐帧中心，不重新读图。三阈值同帧同Z；默认每Z至少80%帧、至少7个Z、总体共同帧75%、全部测试Pattern可计算才推荐。跨候选共同支持可能不同，不以降低覆盖换低不确定度；优先可计算比例，再U90、最大值、中位数及覆盖。逐轴：帧均值方差按OLS斜率权重传播；残差方差扣除预期帧均值噪声残差贡献（负截0），再传播额外残差；阈值扰动最大单方向角差/sqrt(3)为矩形假设下的情景分量，三项平方和开根号。U_proxy=2*sqrt(u_x^2+u_y^2)，仅为算法比较代理，非完整扩展不确定度或二维95%覆盖区。帧/Z独立、局部阈值边界、额外残差模型均待验证；无绝对真值、平台误差或跨FOV相关性。保留旧rank_threshold_study作诊断，新入口不再分别以RMS/SD/阈值敏感性硬筛选。Recommendation简表，BestPatterns仅第一候选逐点分量，AllCandidates/AllPatterns审计数据；目标默认cfg.target_U_mrad仅显示比例不作资格门限。多FOV须同一阈值扫描配置，推荐cfg继承第一份数据的采集设置，正式测量前修改x_mm/z_mm/nframe。研究未做MAD、异常Z或焦窗。旧MAT若只测试少数Pattern只能覆盖这些，正式优化建议ids=[]。未在MATLAB运行test_threshold_uncertainty。

## V0.6.7 全FOV自动优化
```matlab
cfg=cfg_raw_measurement(); % 设置真实z_mm、nframe
opt=optimize_threshold_folder([],cfg); % 选原图目录，交互调试后自动全FOV全参考Pattern扫描并排名
if ~isempty(opt)&&~isempty(opt.recommended_cfg), cfg=opt.recommended_cfg; end
% 无GUI批处理：[studies,cfg,out]=threshold_study_folder([],cfg,-2000:500:2000);
% opt=rank_threshold_uncertainty(studies,struct(),out,cfg);
``
目录自动识别全部标准命名X_<坐标>.tif，按X降序，校验页数/位深；不接受不规范名称或重复坐标。交互窗口FOV下拉、当前帧全图固定参考ID（可点击）、局部灰度/二值及外圆和几何中心、扫描附加偏置向量（支持start:step:end）。GUI参考ID固定于进入时的配置；正式扫描按最终配置重新识别参考，ID和数量可能改变；全部Pattern指Z=0参考成功识别的完整图案，未识别/遮挡图案不在统计内。IsoData/Otsu自动互为对照；fixed只扫描固定阈值。滤波与直方图设置统一冻结，不自动联合搜索。统一目录Studies保存各FOV MAT/CSV（无逐点图和Excel），FOV_Manifest和统一uncertainty_ranking.xlsx；最佳配置保留所有X。Recommendation新增最差FOV U90（主排序，覆盖率后）、定位SD P90、跨Z RMS P90；BestFOVs逐FOV，BestPatterns逐点，AllFOVs/AllPatterns审计。Outer圆拟合RMS保留原1px几何QC，输出共同有效帧的圆RMS P90及两算法中心差P90，不重复合成至U_proxy。test_mask_burr提供已知中心毛刺合成诊断，未在MATLAB运行。不同候选支持仍可能不同，独立验证及完整测量不确定度尚待完成。

## V0.6.7.1 GUI语法修复
修复 threshold_lab.m 第103行被截断的字符向量及重复函数尾部；阈值扫描字符串解析独立为 parse_threshold_offsets.m，支持整数DN向量及start:step:end，不使用eval；修复父函数FOV X坐标与局部ROI x索引重名。更新仓库后 clear functions，原 optimize_threshold_folder 调用不变。附 test_parse_threshold_offsets，未在MATLAB运行。

## V0.6.8 Outer-only 图像域优化
```matlab
cfg=cfg_raw_measurement(); cfg.z_mm=-2:.5:2; cfg.nframe=10; % 按实际采集修改
opt=optimize_threshold_folder([],cfg);
if ~isempty(opt)&&~isempty(opt.recommended_cfg), cfg=opt.recommended_cfg; end
% 正式远心度：results=run_raw_measurement([],cfg);
% 已完成新扫描后可用 rank_center_quality([]) 选择 study_manifest.mat 重新评价。
``
新版入口只运行Outer；旧单FOV threshold_study/rank_threshold_uncertainty保留历史兼容，不要用于新版优化。全FOV全参考Pattern、IsoData/Otsu互为对照（fixed仅扫描fixed），默认关闭去噪，GUI固定扫描范围。独立灰度同Z平移估计：高通加窗互相关，两半图像亚像素峰值须一致；失败帧不纳入比较，非严格纯算法误差。共同完整圆支持跨所有通过初筛的候选固定，默认各Pattern每Z80%帧、至少7Z、总体75%共同帧；若共同支持不足不给推荐。CQI=sqrt(SD_corrected^2+D90^2/3)，D90为同帧±h中心差最大值的P90；不计算跨Z斜率或mrad。按最差FOV CQI90、全局CQI90、CQImax排序，保存原始/补偿SD、阈值敏感性和圆RMS。只输出两张综合图。部分圆仅Outer尝试实际图像边界，剔除边界截线，鲁棒自由半径拟合，有效圆弧严格>240°、RMS及条件数QC；正式启用须通过实测完整圆模拟裁切验证（冻结原全图阈值、245/270/300度四方向，每角度至少20样本、90%成功、P90偏差<=0.05px），失败则禁用；若完整圆覆盖不足则不推荐。现有正式测量frames增加arc_deg；旧接口仍支持历史算法。完整圆基准不是真值，运动补偿及阈值矩形假设待验证。未在MATLAB执行测试。

V0.6.8 补充：Outer 在可能触及物理边缘时先检查裁切外轮廓，避免误识别为完整内圆；部分圆未启用或几何条件不满足时拒绝。MotionQuality 记录各FOV/Z灰度配准有效帧比例。当前公共完整圆支持不足时不给自动推荐，不静默删去困难Pattern；可缩小扫描范围或检查配准失败。正式测量仍重新识别参考Pattern，若更换数据需重新验证。

## V0.6.8.1 共同完整圆覆盖及部分圆独立验证
旧 study_manifest.mat 可直接重排：
```matlab
clear functions; rehash; addpath('measurement');
opt=rank_center_quality([]); % 选择原优化目录 study_manifest.mat
winopen(opt.output);
``
不重新扫描阈值/识别全部原图；新建原结果目录 ReRank_...，不覆盖。新增中心质量默认门限：全局共同可比较Pattern比例95%，每FOV90%，初筛仍全部Pattern、每Z80%帧、至少7Z、总体75%帧。旧cfg自动补齐。共同完整圆公共帧集合不变，合格候选按最差FOV CQI90、全局CQI90、CQImax排序。ComparisonExclusions/BestPatterns/AllPatterns记录裁切、共同帧、配准和有效Z等损失原因；图2显示真实共同覆盖率。图1将圆RMS移出CQI成分图，只在文字区展示QC。部分圆验证不决定算法推荐；通过才开启，失败或缺原始图像时禁用，推荐保留。默认仍自动读取少量原图做模拟裁切；若仅想重排不读任何原图，可在载入manifest的c.center_quality.validate_partial=false后调用 rank_center_quality(m.studies,m.c)。FormalCoveragePreview保存选定阈值和部分圆开关下的预估覆盖，不是正式测量验收。旧的原始图像路径需要仍可访问才能进行裁切验证。未在MATLAB执行测试。

## V0.6.9 独立SD与Circle RMS评价
取消新版优化的CQI及正负阈值扰动三元组，每个扫描点独立评价，包括扫描端点。保持原固定公共完整圆帧、公平比较和95%/90%覆盖门限，初筛仍要求全部Pattern。中心定位重复性为同Z补偿后二维SD的跨有效Z均方根；外圆径向RMS取同一有效Z/帧的P90；再跨Pattern P90。优先最小化最差FOV SD90，再最小化最差FOV RMS90、全局SD90、全局RMS90；不加权，另标记两项最差FOV指标的Pareto非支配候选，方便人工权衡。RMS不是圆心绝对误差。两张报告：SD/RMS扫描及Pareto对比、FOV及Pattern双指标分布。原有study_manifest.mat直接rank_center_quality([])重排，旧MAT数据无需重扫；部分圆验证独立保留。legacy center_quality_metrics.m及旧CQI测试仅供历史复现，不再调用。扫描仍包含0偏置参考，不要求对称间隔。新增test_center_repeatability_metrics，未在MATLAB执行。

## V0.6.9.1 推荐参数独立全视场质量评价
排名及图1不变，仍使用全部合格候选的共同有效完整圆数据。图2 Field_Quality 改为选中参数自身有效帧重新统计SD及Circle RMS，完全不依赖其他阈值。仅纳入部分圆验证通过且弧覆盖严格大于240°的部分圆；保持每Z 80%帧、至少7Z、总体75%帧、运动补偿QC。图2黑色x表示当前参数自身有效数据不足或指标计算无效，而非共同数据集不足。无正式推荐时明确标记EXPLORATORY，并禁用部分圆。MAT新增selected_patterns/selected_fovs/selected_summary/selected_exclusions/selected_status；Excel新增SelectedPatterns、SelectedFOVs、SelectedSummary、SelectedExclusions，旧BestPatterns/BestFOVs及ComparisonExclusions仍为排名统计口径。旧manifest可直接重新排名，不重扫原图（部分圆验证仍可能读取少量原图）；新增test_selected_field_quality，尚未在MATLAB执行。

## V0.6.9.2 中文结果图
两张优化结果图标题、坐标轴、图例、推荐参数、覆盖率及部分圆状态改用中文，优先使用系统已安装的中文字体。图1明确为共同完整圆数据排名统计，显示初筛有效Pattern数、共同可比较Pattern数、单视场最低可比较率、补偿前SD90及部分圆偏差P90门限；图2为选定参数自身有效数据。保留原MAT/CSV/Excel字段名以兼容脚本，Guide_CN补充释义。算法、排序和默认门限不变。旧结果可直接用 rank_center_quality([]) 重排；如需试用0.10 px门限，载入manifest后显式设置 m.c.center_quality.partial_validation_limit_px=.10，再调用 rank_center_quality(m.studies,m.c)。仍需原图执行部分圆验证。未在MATLAB实际验证字体渲染。
