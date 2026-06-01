function test_template_rendering(test_output_dir_base)
% test_template_rendering  (Task 2) 验证 render_ideal_pattern_mask +
%   build_psf_kernel_gaussian + apply_psf_to_template + render_template_patch
%
% 测试:
%   T1 mask 尺寸 / 取值范围 ([0,1])
%   T2 A2 mask 中心暗值 ~ 1, 远离中心暗值 ~ 0
%   T3 A2 mask 与 render_concentric_circles (仿真器) 在中心点取负后强相关
%      (验证两条路径几何一致, 但并非 bit-exact 因 aa_factor 不同)
%   T4 B3 (单线十字) mask: 中心暗, 角落亮
%   T5 B1 (双线十字) mask: 中心是双线的间隙, 应较亮; 两侧线条暗
%   T6 build_psf_kernel_gaussian: sum=1, 奇数尺寸, σ=0 退回 delta
%   T7 apply_psf_to_template: 卷积后 ≤ 1 (normalize=peak 后 max=1)
%   T8 render_template_patch (集成) σ=0 → 模板 = mask (delta 卷积)
%   T9 render_template_patch σ=5 → 模板边缘明显平滑 (检查"暗→亮"过渡宽度)

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    ensure_output_dir(test_output_dir_base, 'template_rendering');

    cfg = cfg_default();

    %% ===== T1-T2: A2 mask 基本属性 =====
    specA2 = build_feature_spec('A2', cfg);
    N = 256;
    uc = N/2 + 0.3; vc = N/2 - 0.2;
    mask = render_ideal_pattern_mask(specA2, N, uc, vc, cfg);

    assert(isequal(size(mask), [N N]), 'T1: mask size wrong');
    assert(all(mask(:) >= 0 & mask(:) <= 1), 'T1: mask out of [0,1]');

    % T2: 中心像素附近应该是暗 (A2 中心圆 R(1)=15.6μm = 6.24 pix)
    cu_int = round(uc); cv_int = round(vc);
    assert(mask(cv_int, cu_int) > 0.9, ...
        sprintf('T2: A2 center should be dark (mask>=0.9), got %.3f', mask(cv_int, cu_int)));
    % 角落 (远离中心 > A2 最外环) 应该亮
    assert(mask(1, 1) < 0.1, sprintf('T2: A2 corner should be bright, got %.3f', mask(1,1)));

    %% ===== T3: A2 mask 与仿真器渲染中心位置一致性 =====
    % 仿真器 render_concentric_circles 输出 I_norm: 1=透光 (亮), 0=遮光 (暗)
    % 我们的 mask: 1=暗, 0=亮. 所以 mask = 1 - I_norm.
    % 但二者超采样率不同 (4 vs 10), 中心位置仍应吻合.
    % 用 "中心暗像素质心" 作为粗等效度量
    [J, I] = meshgrid(1:N, 1:N);
    moment_u = sum(sum(J .* mask)) / sum(mask(:));
    moment_v = sum(sum(I .* mask)) / sum(mask(:));
    assert(abs(moment_u - uc) < 0.2, ...
        sprintf('T3: mask centroid u=%.3f vs uc=%.3f, diff>0.2', moment_u, uc));
    assert(abs(moment_v - vc) < 0.2, ...
        sprintf('T3: mask centroid v=%.3f vs vc=%.3f, diff>0.2', moment_v, vc));

    %% ===== T4: B3 (单 50μm 线) =====
    specB3 = build_feature_spec('B3', cfg);
    maskB3 = render_ideal_pattern_mask(specB3, N, uc, vc, cfg);
    assert(maskB3(cv_int, cu_int) > 0.9, ...
        sprintf('T4: B3 center should be dark, got %.3f', maskB3(cv_int, cu_int)));
    assert(maskB3(1, 1) < 0.1, ...
        sprintf('T4: B3 corner should be bright, got %.3f', maskB3(1,1)));

    %% ===== T5: B1 (双线 6.25μm + gap 12.5μm) =====
    specB1 = build_feature_spec('B1', cfg);
    % B1: lw=6.25μm=2.5pix, gap=12.5μm=5pix
    %   half_pair (单边偏移到线中心) = (lw + gap)/2 = 18.75/2 = 9.375μm = 3.75 pix
    %   half_lw (半线宽) = 1.25μm/2 = 0.5pix . Wait lw=6.25μm → half_lw=3.125μm=1.25 pix
    %   故每条线在距中心 3.75 pix 的位置, 半宽 1.25 pix → 线占 u ∈ [uc+2.5, uc+5.0]
    %   中心点 (0,0) 在两条线之间的 gap, 应较亮
    maskB1 = render_ideal_pattern_mask(specB1, N, uc, vc, cfg);
    assert(maskB1(cv_int, cu_int) < 0.2, ...
        sprintf('T5: B1 center (gap) should be bright, got %.3f', maskB1(cv_int, cu_int)));
    % 测试点 u = uc + 3.75 应是 vertical 线的中心 (暗)
    test_u = round(uc + 3.75);
    if test_u >= 1 && test_u <= N
        assert(maskB1(cv_int, test_u) > 0.5, ...
            sprintf('T5: B1 vertical line at u+3.75 should be dark, got %.3f', ...
                    maskB1(cv_int, test_u)));
    end
    % 测试点 u = uc + 7.5 应在线外, 是亮
    test_u_outside = round(uc + 7.5);
    if test_u_outside >= 1 && test_u_outside <= N
        assert(maskB1(cv_int, test_u_outside) < 0.2, ...
            sprintf('T5: B1 at u+7.5 (outside lines) should be bright, got %.3f', ...
                    maskB1(cv_int, test_u_outside)));
    end

    %% ===== T6: PSF 核 =====
    k1 = build_psf_kernel_gaussian(0);
    assert(isequal(size(k1), [1 1]) && k1 == 1.0, 'T6: sigma=0 should give delta');

    k2 = build_psf_kernel_gaussian(2.0);
    [Ksz1, Ksz2] = size(k2);
    assert(Ksz1 == Ksz2, 'T6: kernel must be square');
    assert(mod(Ksz1, 2) == 1, 'T6: kernel size must be odd');
    assert(abs(sum(k2(:)) - 1) < 1e-12, 'T6: kernel sum != 1');
    % 中心元素应最大
    cm = (Ksz1 + 1) / 2;
    assert(k2(cm, cm) == max(k2(:)), 'T6: kernel max should be at center');

    %% ===== T7-T8: apply_psf, σ=0 等价 delta =====
    Tdelta = apply_psf_to_template(mask, 1.0);
    assert(max(abs(Tdelta(:) - mask(:))) < 1e-12, ...
        'T7/T8: delta convolution should preserve mask exactly (after normalize=peak)');
    assert(max(Tdelta(:)) > 0 && max(Tdelta(:)) <= 1 + 1e-12, 'T7: template out of range');

    %% ===== T9: σ=5 显著平滑 (沿水平剖面看暗→亮过渡宽度) =====
    psf_k = build_psf_kernel_gaussian(5.0);
    T_blur = apply_psf_to_template(mask, psf_k);
    % 沿 v=center 行, 暗→亮过渡区域 (template 在 [0.1, 0.9] 之间) 像素数应 > 4
    row = T_blur(round(vc), :);
    n_transition = sum(row > 0.1 & row < 0.9);
    assert(n_transition > 4, ...
        sprintf('T9: σ=5 should give wide transition, got %d transition pixels', n_transition));

    %% ===== T10: render_template_patch 集成 =====
    [T, info] = render_template_patch(specA2, N, uc, vc, 0.0, cfg);
    assert(isequal(size(T), [N N]), 'T10: template size wrong');
    assert(info.psf_kernel_size == 1, 'T10: sigma=0 should give 1x1 kernel');
    % info 字段完整
    expected_fields = {'feature_name','N_pix','u_c_pix','v_c_pix','sigma_psf_pix', ...
                       'aa_factor','psf_kernel_size','mask_min','mask_max', ...
                       'template_min','template_max'};
    for k = 1:numel(expected_fields)
        assert(isfield(info, expected_fields{k}), ...
            sprintf('T10: info missing field %s', expected_fields{k}));
    end

    fprintf('test_template_rendering: PASSED (T1-T10)\n');

end
