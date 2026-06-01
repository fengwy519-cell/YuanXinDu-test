function result = fit_feature_center(I_DN, u_init_pix, v_init_pix, ...
                                     feature_spec, cfg, z_mm)
% fit_feature_center - 按 feature_spec.type 调度到具体拟合器
%
% 输入:
%   I_DN, u_init, v_init    同 fit_A2_center
%   feature_spec            build_feature_spec(name, cfg) 输出, 含 .type
%                             'concentric'  → fit_concentric_center(R_um_arr)
%                             'crosshair'   → fit_crosshair_center
%   cfg
%   z_mm                    (可选) 离焦, 用于 Tier-2 兜底
%
% 输出 result: schema 完全一致, 见 fit_A2_center 文档.

    if nargin < 6, z_mm = NaN; end

    switch feature_spec.type
        case 'concentric'
            result = fit_concentric_center(I_DN, u_init_pix, v_init_pix, ...
                                           feature_spec.R_um_arr, cfg, z_mm);
        case 'crosshair'
            result = fit_crosshair_center(I_DN, u_init_pix, v_init_pix, ...
                                          feature_spec, cfg, z_mm);
        otherwise
            error('fit_feature_center:bad_type', ...
                  'unknown feature_spec.type: %s', feature_spec.type);
    end
end
