function [gradT_u_vec, gradT_v_vec, info] = template_jacobian_center_fd( ...
        theta, ctx, h_pix)
% template_jacobian_center_fd  (Task 4A) 模板 Jacobian — FD 路径 (fallback / 校验)
%
% 用法:
%   [gu, gv]       = template_jacobian_center_fd(theta_hat, ctx);
%   [gu, gv]       = template_jacobian_center_fd(theta_hat, ctx, 0.5);
%   [gu, gv, info] = template_jacobian_center_fd(...);
%
% 输入:
%   theta = [u_c; v_c]   2×1, 当前中心估计 (image 坐标 pix)
%   ctx                  fit_template_center 的 ctx struct (含 feature_spec /
%                        sigma_psf_pix / cfg / N_win / u_lo / v_lo /
%                        mask_lin_idx / ...)
%   h_pix                FD 步长 (默认 0.5 pix, 平衡截断误差 / 数值噪声)
%
% 输出:
%   gradT_u_vec    [n × 1] ∂T_i / ∂u_c
%   gradT_v_vec    [n × 1] ∂T_i / ∂v_c
%   info           struct:
%                    .method      'central_diff_two_render'
%                    .h_pix
%                    .n_renders   = 4 (本路径成本)
%
% 算法:
%   ∂T/∂u_c ≈ (T(u_c + h, v_c) - T(u_c - h, v_c)) / (2h)
%   ∂T/∂v_c ≈ (T(u_c,   v_c + h) - T(u_c, v_c - h)) / (2h)
%   4 次 render_template_patch.
%
% 用途:
%   - opts.jacobian_mode = 'fd' 时作为主路径 (例如解析路径异常时);
%   - opts.jacobian_mode = 'both' 时与解析路径相互校验 (T1 / 集成测试).

if nargin < 3 || isempty(h_pix), h_pix = 0.5; end

theta = theta(:);
n_renders = 0;

[T_u_plus, n_renders]  = render_at(theta + [h_pix; 0], ctx); n_renders = n_renders + 1;
[T_u_minus, ~]         = render_at(theta - [h_pix; 0], ctx); n_renders = n_renders + 1;
[T_v_plus, ~]          = render_at(theta + [0; h_pix], ctx); n_renders = n_renders + 1;
[T_v_minus, ~]         = render_at(theta - [0; h_pix], ctx); n_renders = n_renders + 1;

gradT_u_vec = (T_u_plus - T_u_minus) / (2 * h_pix);
gradT_v_vec = (T_v_plus - T_v_minus) / (2 * h_pix);

info = struct( ...
    'method',    'central_diff_two_render', ...
    'h_pix',     h_pix, ...
    'n_renders', n_renders);

end


function [T_vec, n_ren] = render_at(theta, ctx)
% Render template at theta, extract values at active pixels.
u_c_tpl = theta(1) - ctx.u_lo + 1;
v_c_tpl = theta(2) - ctx.v_lo + 1;
T_full = render_template_patch(ctx.feature_spec, ctx.N_win, ...
                                u_c_tpl, v_c_tpl, ctx.sigma_psf_pix, ctx.cfg);
T_vec = T_full(ctx.mask_lin_idx);
n_ren = 1;
end
