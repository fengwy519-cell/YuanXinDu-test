function save_simulation_with_overlay(patch, fr, feature_spec, cfg, z_mm, ...
                                       sim_path, ovl_path)
% save_simulation_with_overlay - 存仿真图 + 拟合 overlay 图
%
% sim_path: 仿真 patch.I_DN 原图 (灰度, autoscale)
% ovl_path: overlay 图 (仿真图 + 拟合中心十字 + 特征轮廓 + bg mask 边界)
%           标题含 pattern, z, qc 状态, σ_u, σ_v
%
% 输入:
%   patch          simulate_feature_patch 输出 (.I_DN, .psf_sigma_used_pix)
%   fr             fit_feature_center 输出 (.u_c_pix, .v_c_pix, .qc_pass,
%                                            .qc_reason, .sigma_center_u_pix, ...)
%   feature_spec   build_feature_spec 输出
%   cfg            cfg_default
%   z_mm           当前 z (用于标题 + PSF σ 信息)
%   sim_path       仿真图保存路径
%   ovl_path       overlay 图保存路径

    I = double(patch.I_DN);
    [H, W] = size(I);

    % --- 仿真图 ---
    fig = figure('Visible', 'off', 'Position', [100, 100, 540, 540]);
    imagesc(I); colormap(gray); axis image; colorbar;
    title(sprintf('%s sim @ z=%+.2f mm  (PSF σ=%.2f pix)', ...
                  feature_spec.name, z_mm, patch.psf_sigma_used_pix), ...
          'Interpreter', 'none');
    xlabel('u (pix)'); ylabel('v (pix)');
    saveas(fig, sim_path);
    close(fig);

    % --- overlay 图 ---
    fig = figure('Visible', 'off', 'Position', [100, 100, 720, 600]);
    imagesc(I); colormap(gray); axis image; hold on;

    % 拟合中心十字 (只在 qc_pass 时画绿色, fail 时画红色)
    if fr.qc_pass
        col = [0.2, 1.0, 0.2];   % 绿
    else
        col = [1.0, 0.3, 0.3];   % 红
    end
    if ~isnan(fr.u_c_pix) && ~isnan(fr.v_c_pix)
        plot(fr.u_c_pix, fr.v_c_pix, '+', 'Color', col, ...
             'MarkerSize', 18, 'LineWidth', 2);
        plot(fr.u_c_pix, fr.v_c_pix, 'o', 'Color', col, ...
             'MarkerSize', 22, 'LineWidth', 1.4);
    end

    % 特征轮廓 (nominal, 不是拟合后的)
    u0 = W / 2; v0 = H / 2;
    if ~isnan(fr.u_c_pix), u0 = fr.u_c_pix; end
    if ~isnan(fr.v_c_pix), v0 = fr.v_c_pix; end
    draw_feature_outline(feature_spec, cfg, u0, v0);

    % 标题
    sig_str = sprintf('σ_u=%.4f σ_v=%.4f pix', ...
        nz(fr.sigma_center_u_pix), nz(fr.sigma_center_v_pix));
    if fr.qc_pass
        qc_str = sprintf('QC PASS (%s)', char(fr.qc_reason));
    else
        qc_str = sprintf('QC FAIL: %s', char(fr.qc_reason));
    end
    title(sprintf('%s @ z=%+.2f mm | %s | %s', ...
                  feature_spec.name, z_mm, qc_str, sig_str), ...
          'Interpreter', 'none');
    xlabel('u (pix)'); ylabel('v (pix)');

    saveas(fig, ovl_path);
    close(fig);
end


% =====================================================================
function draw_feature_outline(spec, cfg, u_c, v_c)
% 在当前 axes 上画 feature 的 nominal 轮廓 (黄色虚线)
    scale = abs(cfg.M_dimless) / cfg.p_um_per_pix;   % pix per μm

    style = {'Color', [1, 0.85, 0.2], 'LineStyle', '--', 'LineWidth', 1.0};

    switch spec.type
        case 'concentric'
            for k = 1:numel(spec.R_um_arr)
                R_pix = spec.R_um_arr(k) * scale;
                draw_circle(u_c, v_c, R_pix, style);
            end

        case 'crosshair'
            half_len_pix = (spec.length_um / 2) * scale;
            if spec.gap_um > 0
                % 双线: 外缘 + 内缘
                lw_pix  = spec.linewidth_um * scale;
                gap_pix = spec.gap_um * scale;
                % 水平臂 (沿 u 方向): v 方向上下双对边
                v_outer_up = v_c - (gap_pix / 2 + lw_pix);
                v_inner_up = v_c - (gap_pix / 2);
                v_inner_dn = v_c + (gap_pix / 2);
                v_outer_dn = v_c + (gap_pix / 2 + lw_pix);
                plot([u_c - half_len_pix, u_c + half_len_pix], [v_outer_up, v_outer_up], style{:});
                plot([u_c - half_len_pix, u_c + half_len_pix], [v_inner_up, v_inner_up], style{:});
                plot([u_c - half_len_pix, u_c + half_len_pix], [v_inner_dn, v_inner_dn], style{:});
                plot([u_c - half_len_pix, u_c + half_len_pix], [v_outer_dn, v_outer_dn], style{:});
                % 垂直臂
                u_outer_l = u_c - (gap_pix / 2 + lw_pix);
                u_inner_l = u_c - (gap_pix / 2);
                u_inner_r = u_c + (gap_pix / 2);
                u_outer_r = u_c + (gap_pix / 2 + lw_pix);
                plot([u_outer_l, u_outer_l], [v_c - half_len_pix, v_c + half_len_pix], style{:});
                plot([u_inner_l, u_inner_l], [v_c - half_len_pix, v_c + half_len_pix], style{:});
                plot([u_inner_r, u_inner_r], [v_c - half_len_pix, v_c + half_len_pix], style{:});
                plot([u_outer_r, u_outer_r], [v_c - half_len_pix, v_c + half_len_pix], style{:});
            else
                % 单线
                lw_pix = spec.linewidth_um * scale;
                v_up = v_c - lw_pix / 2;
                v_dn = v_c + lw_pix / 2;
                u_l  = u_c - lw_pix / 2;
                u_r  = u_c + lw_pix / 2;
                plot([u_c - half_len_pix, u_c + half_len_pix], [v_up, v_up], style{:});
                plot([u_c - half_len_pix, u_c + half_len_pix], [v_dn, v_dn], style{:});
                plot([u_l, u_l], [v_c - half_len_pix, v_c + half_len_pix], style{:});
                plot([u_r, u_r], [v_c - half_len_pix, v_c + half_len_pix], style{:});
            end
    end
end


function draw_circle(u_c, v_c, R, style)
    th = linspace(0, 2*pi, 120);
    plot(u_c + R * cos(th), v_c + R * sin(th), style{:});
end


function y = nz(x)
    if isnan(x), y = 0; else, y = x; end
end
