function field_uv_map = get_default_field_grid(cfg, pattern_list)
% get_default_field_grid  给一组 pattern 生成默认占位符视场点 (按九宫格 1 mm 间距)
%
% 用法:
%   field_uv_map = get_default_field_grid(cfg, {'A1','A2',...,'B5'})
%
% 设计意图:
%   v0.1.1+ 多 pattern 远心度反算时, 每 (pattern, field_point) 独立反算.
%   实测时 field_uv 由调用方根据"视场分割"步骤填入真实 sensor 坐标;
%   仿真验证时, 本函数提供默认占位符 — 把 9 patterns 按 cfg.grid_layout_3x3
%   定义的九宫格摆放, 中心间距 = cfg.grid_pitch_um (默认 1 mm).
%
%   注意: isolated 仿真中 field_uv 不影响仿真/拟合结果 (仅作 metadata, 用于
%   报告标签和后期 (u,v) 可视化). 实测时它对应"视场分割切出的 ROI 中心",
%   坐标系一致即可.
%
% 输入:
%   cfg            struct, 来自 cfg_default. 用到字段:
%                    .sensor_center_u_pix   sensor 中心 u (1-based pix, 默认 2560.5)
%                    .sensor_center_v_pix   sensor 中心 v (1-based pix, 默认 2560.5)
%                    .grid_pitch_um         相邻 pattern 中心间距 (μm, 默认 1000)
%                    .grid_layout_3x3       3×3 cell 矩阵, pattern 名称布局
%                    .M_dimless, .p_um_per_pix   坐标换算
%   pattern_list   {1xN} cell, 形如 {'A1','A2','B3'}; 可以是任意子集
%
% 输出:
%   field_uv_map   struct, 每个 pattern_name 作为字段名, 值为 struct:
%     .u_sensor_pix    sensor 坐标 u (pix, 1-based; 可为非整数)
%     .v_sensor_pix    sensor 坐标 v (pix, 1-based)
%     .field_id        在 pattern_list 中的序号 (1..N); 用于构造 zone_id_str
%     .layout_row      九宫格行 (1..3); 不在 grid_layout 中的 pattern 为 0
%     .layout_col      九宫格列 (1..3); 同上
%
% 示例:
%   cfg = cfg_default();           % cfg.sensor_center_u/v_pix = 2560.5 (GMAX0505 默认)
%   field_uv_map = get_default_field_grid(cfg, {'A1','A2','B3'});
%   field_uv_map.A1   % top-left:  (2160.5, 2160.5)  即中心 - 400 pix (1 mm/2.5 μm = 400 pix)
%   field_uv_map.B3   % center:    (2560.5, 2560.5)

    %% ========== 1. 计算九宫格间距 (sensor 坐标) ==========
    % grid_pitch_um 是物方间距; 在 sensor 上对应 grid_pitch_um × |M|/p (pix).
    % 例: 1000 μm × 1 / 2.5 = 400 pix.
    pitch_pix = cfg.grid_pitch_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    u0 = cfg.sensor_center_u_pix;
    v0 = cfg.sensor_center_v_pix;

    %% ========== 2. 构造 pattern_name → (row, col) 反查表 ==========
    % cfg.grid_layout_3x3 是 3×3 cell, e.g. {'A1','B1','A2'; 'B2','B3','B4'; 'A3','B5','A4'}.
    % 用 containers.Map 做 O(1) 反查, 避免重复 for-loop strcmp.
    layout = cfg.grid_layout_3x3;
    name_to_rc = containers.Map();
    for r = 1:3
        for c = 1:3
            name_to_rc(layout{r, c}) = [r, c];
        end
    end

    %% ========== 3. 遍历 pattern_list, 填 field_uv_map ==========
    field_uv_map = struct();
    for k = 1:numel(pattern_list)
        pname = pattern_list{k};

        % 默认: 不在九宫格中的 pattern 一律放 sensor 中心 (degenerate case)
        entry = struct( ...
            'u_sensor_pix', u0, ...
            'v_sensor_pix', v0, ...
            'field_id',     k, ...
            'layout_row',   0, ...
            'layout_col',   0);

        % 若该 pattern 在九宫格里, 用 (row-2, col-2) × pitch 给出相对中心偏移
        % (row=1 在上, col=1 在左; 行/列减 2 把中心格映射到 0 偏移)
        if isKey(name_to_rc, pname)
            rc = name_to_rc(pname);
            r = rc(1); c = rc(2);
            entry.u_sensor_pix = u0 + (c - 2) * pitch_pix;
            entry.v_sensor_pix = v0 + (r - 2) * pitch_pix;
            entry.layout_row   = r;
            entry.layout_col   = c;
        end
        field_uv_map.(pname) = entry;
    end
end
