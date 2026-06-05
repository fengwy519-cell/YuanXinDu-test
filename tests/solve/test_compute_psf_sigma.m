function test_compute_psf_sigma(test_output_dir_base)
% test_compute_psf_sigma - PSF σ 公式数值断言测试 (v0.1.1)
%
% 输入:
%   test_output_dir_base   char, 输出基目录 (可选, 默认 'output/test_artifacts')
%
% 测试用例:
%   T1: z=0 时几何项 = 0, 总 σ = σ_Airy
%   T2: z != 0 时几何项主导, σ_psf = sqrt(σ_geo² + σ_Airy²)
%   T3: sub_pix 与 pix 单位换算正确
%   T4: σ 对 z 取绝对值, 即 σ(+z) = σ(-z)
%   T5: 数值参考量级 (z=0.5, z=1.5)
%
% 全部数值断言, 禁止目视检查 (硬性规则 #13).

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    output_dir = ensure_output_dir(test_output_dir_base, 'compute_psf_sigma');

    cfg = cfg_default();

    %% T1: z=0, 几何项应为 0, 只剩 Airy
    [~, info0] = compute_psf_sigma(0, cfg);
    assert(info0.R_geo_um == 0, 'T1: R_geo should be 0 at z=0');
    assert(info0.sigma_geo_um == 0, 'T1: sigma_geo should be 0 at z=0');

    r_airy_expected = 0.61 * cfg.lambda_um / cfg.NA_img_dimless;
    assert(abs(info0.r_Airy_um - r_airy_expected) < 1e-12, ...
        sprintf('T1: r_Airy mismatch, got %g expected %g', ...
                info0.r_Airy_um, r_airy_expected));

    sigma_airy_expected = r_airy_expected * cfg.psf_airy_sigma_factor;
    assert(abs(info0.sigma_Airy_um - sigma_airy_expected) < 1e-12, ...
        'T1: sigma_Airy mismatch');
    assert(abs(info0.sigma_psf_um - sigma_airy_expected) < 1e-12, ...
        'T1: at z=0 sigma_psf must equal sigma_Airy');

    %% T2: z != 0, 几何项主导
    z_test_mm = [0.5, 1.0, 1.5];
    for z = z_test_mm
        [~, info] = compute_psf_sigma(z, cfg);

        R_expected = cfg.NA_obj_dimless * z * 1000;
        assert(abs(info.R_geo_um - R_expected) < 1e-9, ...
            sprintf('T2 z=%.1f: R_geo mismatch', z));

        sigma_geo_expected = R_expected * cfg.psf_geom_disk_to_sigma_factor;
        assert(abs(info.sigma_geo_um - sigma_geo_expected) < 1e-9, ...
            sprintf('T2 z=%.1f: sigma_geo mismatch', z));

        sigma_psf_expected = sqrt(sigma_geo_expected^2 + sigma_airy_expected^2);
        assert(abs(info.sigma_psf_um - sigma_psf_expected) < 1e-9, ...
            sprintf('T2 z=%.1f: sigma_psf mismatch', z));
    end

    %% T3: 单位换算
    [sigma_subpix, info] = compute_psf_sigma(0.5, cfg);
    expected_subpix = info.sigma_psf_um / cfg.sim_sub_pix_um;
    assert(abs(sigma_subpix - expected_subpix) < 1e-12, 'T3: sub_pix unit mismatch');

    expected_pix = info.sigma_psf_um / cfg.p_um_per_pix;
    assert(abs(info.sigma_psf_pix - expected_pix) < 1e-12, 'T3: pix unit mismatch');

    %% T4: σ 对 z 对称
    [s_pos, ~] = compute_psf_sigma(1.5, cfg);
    [s_neg, ~] = compute_psf_sigma(-1.5, cfg);
    assert(abs(s_pos - s_neg) < 1e-12, 'T4: PSF should be symmetric in |z|');

    %% T5: 数值参考量级 (与背景文档第 7 章对照)
    %   z=0.5:  sigma_psf ≈ 17.16 μm ≈ 6.86 pix
    %   z=1.5:  sigma_psf ≈ 51.05 μm ≈ 20.42 pix
    [~, info_05] = compute_psf_sigma(0.5, cfg);
    assert(abs(info_05.sigma_psf_um - 17.16) < 0.1, ...
        sprintf('T5 z=0.5: sigma_psf_um %.2f, expected ~17.16', info_05.sigma_psf_um));
    assert(abs(info_05.sigma_psf_pix - 6.86) < 0.05, ...
        sprintf('T5 z=0.5: sigma_psf_pix %.2f, expected ~6.86', info_05.sigma_psf_pix));

    [~, info_15] = compute_psf_sigma(1.5, cfg);
    assert(abs(info_15.sigma_psf_um - 51.05) < 0.2, ...
        sprintf('T5 z=1.5: sigma_psf_um %.2f, expected ~51.05', info_15.sigma_psf_um));
    assert(abs(info_15.sigma_psf_pix - 20.42) < 0.1, ...
        sprintf('T5 z=1.5: sigma_psf_pix %.2f, expected ~20.42', info_15.sigma_psf_pix));

    %% 写一个 σ vs z 数值表到输出目录 (供审计)
    z_table_mm = -2:0.1:2;
    sigma_table_pix = zeros(size(z_table_mm));
    for k = 1:numel(z_table_mm)
        [~, info] = compute_psf_sigma(z_table_mm(k), cfg);
        sigma_table_pix(k) = info.sigma_psf_pix;
    end
    csv_path = fullfile(output_dir, 'psf_sigma_vs_z.csv');
    fid = fopen(csv_path, 'w');
    if fid == -1
        % CSV 仅为诊断产物, 非本测核心(PSF 数值断言已全过)。输出不可写 / 文件被占用
        % (如 Windows 下被 Excel 锁)时只 warn 跳过, 不让测试失败。
        warning('test_compute_psf_sigma:csv_skip', ...
                'skip CSV artifact: cannot open %s (输出不可写/被占用)', csv_path);
    else
        fprintf(fid, 'z_mm,sigma_psf_pix\n');
        fprintf(fid, '%.2f,%.6f\n', [z_table_mm; sigma_table_pix]);
        fclose(fid);
    end

    fprintf('All compute_psf_sigma tests passed. Artifacts in %s\n', output_dir);
end
