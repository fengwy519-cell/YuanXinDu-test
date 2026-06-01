function stress = build_stress_params(opts)
% build_stress_params  (Task 6) 构造 stress 扰动参数 (注入仿真器, 拟合不知情 → 量 σ_model)
%
% 用法:
%   stress = build_stress_params();                      % 全 off (与非 stress 仿真 bit-exact)
%   stress = build_stress_params(struct('runout_u_pix_per_mm', 0.01));
%   params.stress = stress;  patch = simulate_feature_patch(spec, params, cfg);
%
% 设计: stress 扰动**只注入仿真器**(真实成像侧), 拟合/模板**不知情**(仍用名义几何/
% 平面背景/Gaussian PSF)。于是 θ̂ - θ_true = 该扰动引入的系统误差 = σ_model(Type-B)。
% 全部默认 0/off → 仿真输出与无 stress 路径 bit-exact(每个注入点都有 ~=默认 的守卫)。
%
% σ 对 θ(质心斜率) 的影响关键(承接 nominal E6/E13): **偶-in-z 扰动不偏 θ**(只抬 U);
% θ 的 σ_model 主来自 **odd-in-z / 穿焦不对称**。各旋钮按此标注:
%
% 旋钮 (字段 → 物理来源 / 对 θ 的性质 / 对应测量装置规格):
%   .bg_curvature_DN_per_pix2   背景二次曲率 (DN/pix²); 拟合假设平面 → 失配质心拉偏.
%                               照明/背景非平整度规格. (多为偶/常数, θ 影响视对称性)
%   .runout_u_pix_per_mm        台 runout: 随 z 线性横向漂移 (pix/mm, u 向). **odd-in-z →
%   .runout_v_pix_per_mm        直接伪装成 θ, 最危险**. 测量台 runout 规格.
%   .geom_radial_scale_err      靶标径向尺度相对误差 (0=名义); 拟合用名义几何 → 失配.
%                               靶标制造公差规格. (径向对称 → 多为偶, θ 影响小)
%   .psf_extra_sigma_pix        额外各向同性高斯模糊 (image pix, ≥0); 简易 PSF 失配.
%                               (偶-in-z → 主要抬 U; 真实 Airy⊕几何盘失配下一步实现)
%
% 输出 stress: 含上述全部字段的 struct (缺省填默认), 经 isfield 白名单 + 标量有限校验。

if nargin < 1 || isempty(opts), opts = struct(); end

def = struct( ...
    'bg_curvature_DN_per_pix2', 0, ...
    'runout_u_pix_per_mm',      0, ...
    'runout_v_pix_per_mm',      0, ...
    'geom_radial_scale_err',    0, ...
    'psf_extra_sigma_pix',      0);

stress = def;
on = fieldnames(opts);
for k = 1:numel(on)
    if strcmp(on{k}, 'any_active'), continue; end   % 派生字段, 下方重算; 容忍传回已构造的 struct (幂等)
    assert(isfield(def, on{k}), ...
        'build_stress_params:unknown_field', '未知 stress 字段: %s', on{k});
    stress.(on{k}) = opts.(on{k});
end

fn = fieldnames(def);
for k = 1:numel(fn)
    v = stress.(fn{k});
    assert(isscalar(v) && isnumeric(v) && isfinite(v), ...
        'build_stress_params:bad_value', 'stress.%s 须为有限标量', fn{k});
end
assert(stress.psf_extra_sigma_pix >= 0, ...
    'build_stress_params:bad_psf', 'psf_extra_sigma_pix 须 ≥ 0');
assert(stress.geom_radial_scale_err > -1, ...
    'build_stress_params:bad_geom', 'geom_radial_scale_err 须 > -1');

% 标记是否有任一扰动激活 (供仿真器快速判断走 bit-exact 路径)
stress.any_active = (stress.bg_curvature_DN_per_pix2 ~= 0) ...
    || (stress.runout_u_pix_per_mm ~= 0) || (stress.runout_v_pix_per_mm ~= 0) ...
    || (stress.geom_radial_scale_err ~= 0) || (stress.psf_extra_sigma_pix ~= 0);

end
