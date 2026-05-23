function info = build_grid_layout(cfg)
% build_grid_layout - 计算九宫格中每个图案相对中心 (B3) 的 (du_um, dv_um) 偏移
%
% v0.1.1 layout:
%   row 1 (v = -pitch):   A1 B1 A2
%   row 2 (v =  0):       B2 B3 B4
%   row 3 (v = +pitch):   A3 B5 A4
%   col   (u = -pitch, 0, +pitch)
%
% 输入:
%   cfg  struct, 用到 .grid_layout_3x3 / .grid_pitch_um
%
% 输出:
%   info  struct array (1x9), 每元素:
%     .name        char (e.g. 'A1')
%     .row, .col   1..3
%     .du_um       u 方向偏移 (μm, 相对 B3 中心)
%     .dv_um       v 方向偏移

    layout = cfg.grid_layout_3x3;
    pitch  = cfg.grid_pitch_um;

    % 中心 = (row, col) = (2, 2)
    info = repmat(struct('name', '', 'row', 0, 'col', 0, ...
                         'du_um', 0, 'dv_um', 0), 1, 9);
    k = 0;
    for r = 1:3
        for c = 1:3
            k = k + 1;
            info(k).name  = layout{r, c};
            info(k).row   = r;
            info(k).col   = c;
            info(k).du_um = (c - 2) * pitch;     % col 1=-pitch, 2=0, 3=+pitch
            info(k).dv_um = (r - 2) * pitch;     % row 1=-pitch, 2=0, 3=+pitch
        end
    end
end
