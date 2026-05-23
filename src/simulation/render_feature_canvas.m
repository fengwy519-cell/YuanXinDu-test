function I_norm = render_feature_canvas(N_canvas, u_c_canvas, v_c_canvas, ...
                                        feature_spec, cfg)
% render_feature_canvas - 在超采样画布上渲染单/复合特征图案 (统一入口)
%
% 支持三种 spec.type:
%   'concentric'  : 同心圆 (A1/A2/A3/A4 等). 字段:
%                     .R_um_arr      [1x7] 半径数组 (μm)
%
%   'crosshair'   : 十字线 (B1..B5). 字段:
%                     .length_um     全长 (μm)
%                     .linewidth_um  线宽 (μm)
%                     .gap_um        空隙宽度 (μm); 0 = 单线
%
%   'composite'   : 复合 (九宫格 / 成对图案). 字段:
%                     .subfeatures   cell array of struct, 每个 cell 含:
%                       .type            'concentric' | 'crosshair'
%                       .du_um, .dv_um   相对画布中心 (u_c_canvas, v_c_canvas)
%                                        的偏移 (μm), du 沿 u, dv 沿 v
%                       (其他字段同对应 type 的要求)
%                   多个子特征以 min() 组合 (任一子特征为暗 → 该像素暗).
%                   用 cell array 是因为不同 type 的字段集不同, 无法构成同构 struct array.
%
% 输入:
%   N_canvas        double, 画布尺寸 (sub-pix)
%   u_c_canvas      double, 主中心 u (1-based)
%   v_c_canvas      double, 主中心 v
%   feature_spec    struct (字段见上)
%   cfg             struct
%
% 输出:
%   I_norm          [N_canvas x N_canvas] double ∈ {0, 1}

    switch feature_spec.type
        case 'concentric'
            I_norm = render_concentric_circles(N_canvas, u_c_canvas, v_c_canvas, ...
                                               feature_spec.R_um_arr, cfg);

        case 'crosshair'
            I_norm = render_crosshair(N_canvas, u_c_canvas, v_c_canvas, ...
                                      feature_spec.length_um, ...
                                      feature_spec.linewidth_um, ...
                                      feature_spec.gap_um, ...
                                      cfg);

        case 'composite'
            assert(isfield(feature_spec, 'subfeatures') && ...
                   ~isempty(feature_spec.subfeatures), ...
                'render_feature_canvas: composite needs subfeatures');

            % 用 min() 组合: 暗特征胜出. 初始化为全 1 (亮背景).
            I_norm = ones(N_canvas, N_canvas);
            sub_um_per_pix = cfg.sim_sub_pix_um;

            assert(iscell(feature_spec.subfeatures), ...
                'render_feature_canvas: subfeatures must be cell array');

            for k = 1:numel(feature_spec.subfeatures)
                sf = feature_spec.subfeatures{k};
                % sub-pix 偏移 = μm 偏移 / sub_um_per_pix
                u_sub = u_c_canvas + sf.du_um / sub_um_per_pix;
                v_sub = v_c_canvas + sf.dv_um / sub_um_per_pix;

                switch sf.type
                    case 'concentric'
                        Ik = render_concentric_circles(N_canvas, u_sub, v_sub, ...
                                                       sf.R_um_arr, cfg);
                    case 'crosshair'
                        Ik = render_crosshair(N_canvas, u_sub, v_sub, ...
                                              sf.length_um, sf.linewidth_um, ...
                                              sf.gap_um, cfg);
                    otherwise
                        error('render_feature_canvas:bad_subtype', ...
                              'unknown subfeature type: %s', sf.type);
                end

                I_norm = min(I_norm, Ik);
            end

        otherwise
            error('render_feature_canvas:bad_type', ...
                  'unknown feature_spec.type: %s', feature_spec.type);
    end
end
