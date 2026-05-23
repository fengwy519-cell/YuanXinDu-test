function test_cfg = config_test()
% config_test  仿真不确定度测试模块的参数配置 (v1.0)
%
%   test_cfg = config_test();
%
% 说明:
%   本文件集中管理所有可调参数. 调整测试条件、改 z 列表、改帧数、
%   改背景/噪声等, 都只需修改本文件, 不需改动 run_uncertainty_test 或
%   core/ 下的实现.
%
% 输出 test_cfg struct, 关键字段:
%
%   --- 扫描条件 ---
%   .z_list_mm           [1×n_z] double, 离焦量列表 (mm), -2:0.5:2 = 9 档
%   .N_frames_list       [1×n_N] double, 拍摄帧数列表 (典型 [10,30,50,100])
%   .N_max               max(N_frames_list); 每个 z 实际仿真该帧数, 其余子集取前缀
%
%   --- 真值 (注入到仿真) ---
%   .delta_u_pix         真中心相对窗口几何中心的亚像素偏移 (pix)
%   .delta_v_pix         同上, v 方向
%
%   --- 仿真参数 (透传给 simulate_A2_patch) ---
%   .bg_DN                  平均背景灰度 (DN)
%   .sigma_noise_DN         高斯等效噪声 std (DN)
%   .bg_tilt_u_DN_per_pix   背景 u 方向倾斜 (DN/pix)
%   .bg_tilt_v_DN_per_pix   背景 v 方向倾斜 (DN/pix)
%   .window_size_pix        仿真/拟合窗口大小 (pix); 默认沿用 cfg.fit_window_pix
%
%   --- 拟合控制 ---
%   .enable_tier2        logical, 是否给 fit_A2_center 传 z_mm 启用 Tier-2 兜底
%
%   --- 种子 ---
%   .seed_base           uint32, 帧种子 = seed_base + iz*100000 + frame_id
%                        (跨 z 和跨帧均独立, 保证可复现)
%
%   --- 输出 ---
%   .output_dir_base     char, 输出根目录 (相对项目根)
%   .save_per_frame_csv  logical, 是否输出 per_frame_table.csv (大文件, 9×100 行)
%
%   --- 可视化开关 ---
%   .plot_error_bar      logical
%   .plot_sigma_compare  logical
%   .plot_heatmap        logical
%   .plot_boxplot        logical
%   .plot_scatter_cloud  logical
%   .plot_convergence    logical
%   .export_md_table     logical
%   .show_figs           logical, 是否弹窗 (默认 false, 仅写 PNG)
%
%   --- 散点云图选定的 z ---
%   .scatter_z_list_mm   [1×k] double, 要画散点云的 z 子集 (默认 ±2,±1,0)
%
% v1.0, 2026-05-22

    test_cfg = struct();

    %% ===== Pattern 维度 (v0.1.1+ 新增) =====
    % v0.1.1+ 多 pattern 支持: 对每个 pattern 独立跑 N_max × n_z 仿真+拟合,
    % 输出 per-pattern 子目录, 顶层做对比报告.
    % 默认 = {'A2'} 维持 v0.1.1 行为; 跑 9 patterns 请 override:
    %   run_uncertainty_test(struct('pattern_list', ...
    %       {{'A1','A2','A3','A4','B1','B2','B3','B4','B5'}}))
    test_cfg.pattern_list = {'A2'};

    % field_uv_map: 每 pattern 对应的 sensor 视场点占位符. 实测时由调用方
    % (视场分割步骤) 填入真实 sensor 坐标; 仿真时仅作为 metadata, 不影响
    % 仿真/拟合结果. 默认 = 九宫格按 1 mm 间距摆放, 由 get_default_field_grid
    % 在 run_uncertainty_test 内动态生成 (因为依赖 cfg).
    test_cfg.field_uv_map = [];

    % window_pix_map: 每 pattern 的拟合窗口 (pix). 留空时按 compute_feature_window_pix
    % 自适应算 (A1 ~600, A4 ~100, B5 ~700). 用户可手动覆盖.
    test_cfg.window_pix_map = [];

    %% ===== 扫描条件 =====
    % z 范围 -2:0.5:2 mm: 注意 ±2 mm 超出 cfg 默认 ±1.5 mm, 主要考察 Tier-2 兜底
    test_cfg.z_list_mm       = -2 : 0.5 : 2;
    test_cfg.N_frames_list   = [10, 30, 50, 100];
    test_cfg.N_max           = max(test_cfg.N_frames_list);

    %% ===== 真值: 亚像素偏移 =====
    % 避免恰好整像素 (会掩盖亚像素拟合能力), 取小幅非对称偏移.
    % 注意: delta_u/v_pix 仅是亚像素位置偏移, 与远心度无关.
    %       本模块隐含远心度真值 theta = 0 (真中心对所有 z 固定, 不随 z 漂移).
    %       如需注入 theta != 0, 使用 demos/run_end_to_end_demo 等已有脚本.
    test_cfg.delta_u_pix     = 0.37;
    test_cfg.delta_v_pix     = -0.42;

    %% ===== 仿真参数 (与 demo 默认值一致, 便于横向对比) =====
    test_cfg.bg_DN                  = 2500;
    test_cfg.sigma_noise_DN         = 20;
    test_cfg.bg_tilt_u_DN_per_pix   = 0.5;
    test_cfg.bg_tilt_v_DN_per_pix   = -0.3;
    test_cfg.window_size_pix        = 512;   % 单 pattern (A2) baseline 兼容用; v0.1.1+
                                              % 多 pattern 模式下被 window_pix_map 覆盖

    %% ===== 拟合控制 =====
    test_cfg.enable_tier2    = true;          % 传 z_mm → 启用 R7-only 兜底

    %% ===== 5.1.5 准入判据 =====
    % σ_mean ≤ criterion_sigma_mean_pix  (5.1.5 默认 0.02 pix)
    % N_required = ceil((s_u / criterion)^2), 即满足判据所需最小帧数.
    % 改这个字段就改了所有报告/CSV/图中的判据阈值.
    test_cfg.criterion_sigma_mean_pix = 0.02;

    %% ===== 种子 =====
    % 帧种子 = seed_base + iz*1e5 + frame_id (跨 z / 跨帧均唯一)
    test_cfg.seed_base       = uint32(20260601);

    %% ===== 输出 =====
    test_cfg.output_dir_base = 'simulation_uncertainty_test/results';
    test_cfg.save_per_frame_csv = true;

    %% ===== 可视化开关 (全部默认开) =====
    test_cfg.plot_error_bar     = true;
    test_cfg.plot_sigma_compare = true;
    test_cfg.plot_heatmap       = true;
    test_cfg.plot_boxplot       = true;
    test_cfg.plot_scatter_cloud = true;
    test_cfg.plot_convergence   = true;
    test_cfg.plot_n_required    = true;     % N_required(z) 条形/折线图
    test_cfg.export_md_table    = true;
    test_cfg.generate_report    = true;     % 5.1.5 准入 + V0-V3 + N_required 综合报告
    test_cfg.show_figs          = false;

    %% ===== 散点云图选定的 z =====
    % 默认画 ±2, ±1, 0 五档, 兼顾在焦与极端离焦
    test_cfg.scatter_z_list_mm  = [-2.0, -1.0, 0.0, 1.0, 2.0];
end
