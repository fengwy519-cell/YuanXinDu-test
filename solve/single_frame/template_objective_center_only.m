function [res, alpha, T_vec, design_info] = template_objective_center_only(theta, ctx)
% template_objective_center_only variable-projection 残差函数
%
% 用法 (供 lsqnonlin / 内置 LM 调用):
%   r = template_objective_center_only(theta, ctx);
%
% 用法 (得到完整线性解 / 模板向量):
%   [r, alpha, T_vec] = template_objective_center_only(theta, ctx);
%
% 输入:
%   theta = [u_c; v_c]   非线性参数 (中心 2 个)
%   ctx                  struct, 由 fit_template_center_* 构造, 字段:
%                          .feature_spec    build_feature_spec 输出
%                          .sigma_psf_pix   PSF σ (pix, 固定)
%                          .cfg
%                          .N_win           窗口边长 (pix)
%                          .u_lo, .v_lo     窗口左上 (image pix, 整数, 1-based)
%                          .u_pix, .v_pix   [n × 1] 窗口内有效像素的 image 坐标
%                          .I_vec           [n × 1] 观测值 (double, DN)
%                          .mask_lin_idx    [n × 1] 线性索引, 把 N_win×N_win 模板
%                                           展平后挑出有效像素位置
%
% 输出:
%   res          [n × 1] 残差 r = A*alpha - I  (variable-projection 后)
%   alpha        [4 × 1] 线性参数 [b0; bu; bv; a]
%   T_vec        [n × 1] 当前 theta 下的模板向量
%   design_info  struct, 含 solve_linear_nuisance_qr 的诊断
%
% 设计:
%   观测模型:
%     I_i = b_0 + b_u·(u_i - u_c) + b_v·(v_i - v_c)  -  a·T_i(u_c, v_c)  +  ε_i
%
%   Variable projection: 把线性参数 alpha = [b_0, b_u, b_v, a] 投影出去,
%   外层 lsqnonlin / LM 只对 (u_c, v_c) 做非线性优化.
%
%   当前 PSF 固定 (sigma_psf_pix), 不估计 PSF / scale / 椭圆性 — 自由度
%   控制见 PROJECT_SPEC.md §5.2 (VarPro: 非线性参数仅中心, 线性 nuisance 内层 QR 投影).

u_c = theta(1);
v_c = theta(2);

% 把中心从 image 坐标映射到 template 坐标 (1-based)
u_c_tpl = u_c - ctx.u_lo + 1;
v_c_tpl = v_c - ctx.v_lo + 1;

% 渲染当前假设下的模板 (peak-normalized: max(T)=1 表示暗特征)
% render_opts (aa_factor/psf_radius_factor 等) 可由 ctx 传入 (pixel-locking 实验/调参);
% 缺省走 render_template_patch 默认 (aa=4), 与历史行为 bit-exact.
if isfield(ctx, 'render_opts') && ~isempty(ctx.render_opts)
    T_full = render_template_patch(ctx.feature_spec, ctx.N_win, ...
                                    u_c_tpl, v_c_tpl, ctx.sigma_psf_pix, ctx.cfg, ...
                                    ctx.render_opts);
else
    T_full = render_template_patch(ctx.feature_spec, ctx.N_win, ...
                                    u_c_tpl, v_c_tpl, ctx.sigma_psf_pix, ctx.cfg);
end

T_vec = T_full(ctx.mask_lin_idx);

du = ctx.u_pix - u_c;
dv = ctx.v_pix - v_c;

% 设计矩阵: [1, du, dv, -T]
A_design = [ones(numel(T_vec), 1), du, dv, -T_vec];

[alpha, design_info] = solve_linear_nuisance_qr(A_design, ctx.I_vec);

res = A_design * alpha - ctx.I_vec;

end
