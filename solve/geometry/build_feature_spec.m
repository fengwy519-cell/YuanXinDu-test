function spec = build_feature_spec(feature_name, cfg)
% build_feature_spec - 根据名字 (A1..A4, B1..B5) 构造单特征 spec
%
% 输入:
%   feature_name   char, 'A1'|'A2'|'A3'|'A4'|'B1'|'B2'|'B3'|'B4'|'B5'
%   cfg            struct
%
% 输出:
%   spec  struct, 可直接喂给 render_feature_canvas / 作为 composite 子项

    switch feature_name
        case 'A1'
            spec = struct('type', 'concentric', 'R_um_arr', cfg.A1_R_um, ...
                          'name', 'A1');
        case 'A2'
            spec = struct('type', 'concentric', 'R_um_arr', cfg.A2_R_um, ...
                          'name', 'A2');
        case 'A3'
            spec = struct('type', 'concentric', 'R_um_arr', cfg.A3_R_um, ...
                          'name', 'A3');
        case 'A4'
            spec = struct('type', 'concentric', 'R_um_arr', cfg.A4_R_um, ...
                          'name', 'A4');
        case {'B1', 'B2', 'B3', 'B4', 'B5'}
            lw  = cfg.B_linewidth_um.(feature_name);
            dbl = logical(cfg.B_is_double.(feature_name));
            if dbl
                gap = lw * cfg.B_doubleline_gap_factor;
            else
                gap = 0;
            end
            spec = struct('type', 'crosshair', ...
                          'length_um',    cfg.B_length_um, ...
                          'linewidth_um', lw, ...
                          'gap_um',       gap, ...
                          'is_double',    dbl, ...
                          'name',         feature_name);
        otherwise
            error('build_feature_spec:bad_name', ...
                  'unknown feature_name: %s', feature_name);
    end
end
