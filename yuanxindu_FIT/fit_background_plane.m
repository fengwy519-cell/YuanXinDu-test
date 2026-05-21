function [B_DN, info] = fit_background_plane(I_DN, feature_mask, cfg)
% fit_background_plane  从特征外的背景像素拟合背景平面 (一阶, 必要时二阶).
%
%   [B_DN, info] = fit_background_plane(I_DN, feature_mask, cfg)
%
% 输入:
%   I_DN          [Ny x Nx] double, 输入灰度图 (本函数内部已 cast 为 double)
%   feature_mask  [Ny x Nx] logical, true 表示该像素属于特征区 (排除)
%   cfg           struct, 用到字段:
%                   cfg.fit_min_bg_points          : 背景点数下限
%                   cfg.fit_huber_c_factor         : Huber c
%                   cfg.fit_huber_max_iter         : Huber 最大迭代
%                   cfg.fit_huber_tol              : Huber 收敛容忍
%                   cfg.fit_bg_residual_upgrade_DN : 升二阶残差阈值 (DN)
%
% 输出:
%   B_DN          [Ny x Nx] double, 重建的全图背景
%   info          struct:
%                   order_used         : 1 | 2
%                   rms_resid_DN       : 拟合 RMS 残差 (DN)
%                   n_bg_points        : 实际参与拟合的背景点数
%                   coefficients       : beta 向量
%                   huber_info         : 内部 huber_irls 返回 info
%                   failed             : logical
%                   fail_reason_str    : char
%
% 算法 (严格按 PROMPT_FIT_SIDE):
%   1. 提取 feature_mask==false 的背景像素 (u, v, I)
%   2. 检查 n_bg >= cfg.fit_min_bg_points
%   3. 一阶 design matrix: X = [ones, du, dv], du = u - u_c, dv = v - v_c
%      (u_c = (Nx+1)/2, v_c = (Ny+1)/2, 中心化以改善条件数)
%   4. 调用 huber_irls (add_intercept=false, 因 X 已含 ones 列)
%   5. RMS_resid > cfg.fit_bg_residual_upgrade_DN 时升二阶:
%      X = [ones, du, dv, du^2, du*dv, dv^2]
%   6. 在全图上重建 B_DN
%
% 不使用 inv(); huber_irls 内部也禁用.
%
% v0.1.1, 2026-05-19.

    % ------------------------------------------------------------
    % 0. 输入处理
    % ------------------------------------------------------------
    I_DN = double(I_DN);
    [Ny, Nx] = size(I_DN);

    if ~isequal(size(feature_mask), [Ny, Nx])
        error('fit_background_plane:mask_shape', ...
              'feature_mask size mismatch with I_DN');
    end

    u_c = (Nx + 1) / 2;
    v_c = (Ny + 1) / 2;

    % ------------------------------------------------------------
    % 1. 提取背景像素
    % ------------------------------------------------------------
    [V_grid, U_grid] = ndgrid(1:Ny, 1:Nx);   % V 是行 (y), U 是列 (x)
    bg_mask = ~feature_mask;
    n_bg = nnz(bg_mask);

    info = struct( ...
        'order_used',      1, ...
        'rms_resid_DN',    NaN, ...
        'n_bg_points',     n_bg, ...
        'coefficients',    [], ...
        'huber_info',      struct(), ...
        'failed',          false, ...
        'fail_reason_str', '');

    if n_bg < cfg.fit_min_bg_points
        info.failed = true;
        info.fail_reason_str = sprintf('too_few_bg_points:%d<%d', ...
                                       n_bg, cfg.fit_min_bg_points);
        B_DN = nan(Ny, Nx);
        return;
    end

    u_bg = U_grid(bg_mask);
    v_bg = V_grid(bg_mask);
    I_bg = I_DN(bg_mask);

    du_bg = u_bg - u_c;
    dv_bg = v_bg - v_c;

    % ------------------------------------------------------------
    % 2. 一阶拟合
    % ------------------------------------------------------------
    X1 = [ones(n_bg, 1), du_bg, dv_bg];

    [beta1, hinfo1] = huber_irls(X1, I_bg, ...
        cfg.fit_huber_c_factor, cfg.fit_huber_max_iter, cfg.fit_huber_tol, false);

    if hinfo1.failed
        info.failed = true;
        info.fail_reason_str = sprintf('huber_failed_order1:%s', ...
                                       hinfo1.fail_reason_str);
        info.huber_info      = hinfo1;
        B_DN = nan(Ny, Nx);
        return;
    end

    resid1   = I_bg - X1 * beta1;
    rms_res1 = sqrt(mean(resid1 .^ 2));

    % ------------------------------------------------------------
    % 3. 判断是否升二阶
    % ------------------------------------------------------------
    if rms_res1 <= cfg.fit_bg_residual_upgrade_DN
        % 一阶足够
        info.order_used   = 1;
        info.rms_resid_DN = rms_res1;
        info.coefficients = beta1;
        info.huber_info   = hinfo1;

        % 重建全图
        DU_full = U_grid - u_c;
        DV_full = V_grid - v_c;
        B_DN    = beta1(1) + beta1(2) * DU_full + beta1(3) * DV_full;

    else
        % 升二阶
        X2 = [ones(n_bg, 1), du_bg, dv_bg, du_bg .^ 2, du_bg .* dv_bg, dv_bg .^ 2];

        [beta2, hinfo2] = huber_irls(X2, I_bg, ...
            cfg.fit_huber_c_factor, cfg.fit_huber_max_iter, cfg.fit_huber_tol, false);

        if hinfo2.failed
            % 二阶失败 — 回退一阶结果
            info.order_used      = 1;
            info.rms_resid_DN    = rms_res1;
            info.coefficients    = beta1;
            info.huber_info      = hinfo1;
            info.failed          = false;   % 一阶仍可用
            info.fail_reason_str = sprintf('order2_failed_fallback:%s', ...
                                           hinfo2.fail_reason_str);

            DU_full = U_grid - u_c;
            DV_full = V_grid - v_c;
            B_DN    = beta1(1) + beta1(2) * DU_full + beta1(3) * DV_full;
        else
            resid2   = I_bg - X2 * beta2;
            rms_res2 = sqrt(mean(resid2 .^ 2));

            info.order_used   = 2;
            info.rms_resid_DN = rms_res2;
            info.coefficients = beta2;
            info.huber_info   = hinfo2;

            DU_full = U_grid - u_c;
            DV_full = V_grid - v_c;
            B_DN    = beta2(1) ...
                    + beta2(2) * DU_full ...
                    + beta2(3) * DV_full ...
                    + beta2(4) * DU_full .^ 2 ...
                    + beta2(5) * DU_full .* DV_full ...
                    + beta2(6) * DV_full .^ 2;
        end
    end
end
