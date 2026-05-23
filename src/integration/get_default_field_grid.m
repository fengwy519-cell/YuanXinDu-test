function field_uv_map = get_default_field_grid(cfg, pattern_list)
% get_default_field_grid - 给一组 pattern 生成默认占位符视场点 (按九宫格)
%
% v0.1.1+ 多 pattern 远心度反算时, 每个 (pattern, field_point) 独立反算.
% 实测时 field_uv 由用户根据视场分割结果输入. 仿真验证时本函数提供默认占位符:
%   - 若 pattern_name 出现在 cfg.grid_layout_3x3 中, 使用该位置 (按 1 mm 间距)
%   - 否则全部叠在 sensor 中心 (0, 0)
% 坐标系: sensor 中心为原点 (即 sensor_center_u_pix, sensor_center_v_pix),
%        u 正方向向右, v 正方向向下.
%
% 输入:
%   cfg            struct, 用到 .sensor_center_*_pix, .grid_layout_3x3, .grid_pitch_um
%   pattern_list   {1xN} cell, 形如 {'A1','A2',...,'B5'}
%
% 输出:
%   field_uv_map   struct, 每个 pattern 一个字段:
%     .(pattern_name).u_sensor_pix    sensor 坐标 u (pix, 1-based)
%     .(pattern_name).v_sensor_pix    sensor 坐标 v (pix, 1-based)
%     .(pattern_name).field_id        在 list 中的序号 (1..N)
%     .(pattern_name).layout_row      九宫格行 (1..3, 缺省 0)
%     .(pattern_name).layout_col      九宫格列 (1..3, 缺省 0)
%
% 示例:
%   cfg = cfg_default(); cfg.sensor_center_u_pix = 2048; cfg.sensor_center_v_pix = 2048;
%   field_uv_map = get_default_field_grid(cfg, {'A1','A2','B3'});
%   field_uv_map.A1   % .u_sensor_pix=1648, .v_sensor_pix=1648 (top-left, -400 pix)
%   field_uv_map.B3   % .u_sensor_pix=2048, .v_sensor_pix=2048 (center)

    pitch_pix = cfg.grid_pitch_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    u0 = cfg.sensor_center_u_pix;
    v0 = cfg.sensor_center_v_pix;

    % 构造 pattern_name → (row, col) 反查表
    layout = cfg.grid_layout_3x3;
    name_to_rc = containers.Map();
    for r = 1:3
        for c = 1:3
            name_to_rc(layout{r, c}) = [r, c];
        end
    end

    field_uv_map = struct();
    for k = 1:numel(pattern_list)
        pname = pattern_list{k};
        entry = struct( ...
            'u_sensor_pix', u0, ...
            'v_sensor_pix', v0, ...
            'field_id',     k, ...
            'layout_row',   0, ...
            'layout_col',   0);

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
