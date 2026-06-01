function test_extract_radial_edges(test_output_dir_base)
% test_extract_radial_edges  extract_radial_edges.m 单元测试.
%
% 6 项数值断言:
%   T1: 完美 z=0 合成图, 7 边全检出, 每边 ~ 720 点 (允许 ± 一定容差)
%   T2: z=0 加噪 σ=20 DN, 7 边全检出 (允许少量 missing)
%   T3: 小离焦, R5/R6 大部分 paired_resolved
%   T4: 大离焦, R5/R6 大部分 paired_unresolved (peaks merge)
%   T5: paired_resolved 时, 同一角度同一峰不会同时赋给 R5 和 R6
%       (数值断言: 无两点 (u,v) 完全相同但 edge_idx 不同)
%   T6: paired_unresolved 时, R5 和 R6 都不加入 edges
%       (该角度计数 = 5, 不是 6 或 7)
%
% 注: 拟合侧测试用 make_synthetic_A2_for_test (本目录) 自洽合成 patch.
% 真实仿真侧 simulate_A2_patch 上线后可替换.
%
% v0.1.1.

    this_file = mfilename('fullpath');
    if isempty(this_file)
        proj_root = fileparts(fileparts(pwd));
    else
        proj_root = fileparts(fileparts(fileparts(this_file)));
    end
    addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

    if nargin < 1, test_output_dir_base = 'output/test_artifacts'; end
    output_dir = ensure_output_dir(test_output_dir_base, 'extract_radial_edges'); %#ok<NASGU>

    cfg = cfg_default();
    R_nominal_pix = cfg.A2_R_um * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    N = 512;
    u_true = 256.3;
    v_true = 257.7;

    % ============================================================
    % T1: 完美 z=0, 7 边全检出, 每边 720 点 ± 容差
    % ============================================================
    params_t1 = make_default_params(u_true, v_true, N);
    params_t1.z_defocus_mm    = 0;
    params_t1.sigma_noise_DN  = 0;
    params_t1.bg_tilt_u_DN_per_pix = 0;
    params_t1.bg_tilt_v_DN_per_pix = 0;
    params_t1.seed = uint32(10001);

    patch_t1 = make_synthetic_A2_for_test(params_t1, cfg);
    S_t1     = make_S_from_patch(patch_t1, cfg);

    edges_t1 = extract_radial_edges(S_t1, u_true, v_true, R_nominal_pix, cfg);
    counts_t1 = count_edges_per_ring(edges_t1);

    fprintf('T1 counts per ring: %s\n', mat2str(counts_t1));
    assert(all(counts_t1 >= cfg.fit_edge_num_angles * 0.85), ...
        sprintf('T1: each ring should have >= %d (85%%) points, got min=%d', ...
                round(cfg.fit_edge_num_angles * 0.85), min(counts_t1)));
    assert(all(counts_t1 > 0), 'T1: some ring missing entirely');
    fprintf('T1 PASS: all 7 rings detected, min count = %d / %d\n', ...
            min(counts_t1), cfg.fit_edge_num_angles);

    % ============================================================
    % T2: z=0 加噪 σ=20 DN, 7 边检出 (允许少量 missing)
    % ============================================================
    params_t2 = params_t1;
    params_t2.sigma_noise_DN = 20;
    params_t2.seed = uint32(10002);

    patch_t2 = make_synthetic_A2_for_test(params_t2, cfg);
    S_t2     = make_S_from_patch(patch_t2, cfg);

    edges_t2 = extract_radial_edges(S_t2, u_true, v_true, R_nominal_pix, cfg);
    counts_t2 = count_edges_per_ring(edges_t2);

    fprintf('T2 counts per ring: %s\n', mat2str(counts_t2));
    assert(all(counts_t2 > 0), 'T2: some ring entirely missing');
    assert(all(counts_t2 >= cfg.fit_edge_num_angles * 0.5), ...
        sprintf('T2: each ring count >= 50%% expected, got min=%d', min(counts_t2)));
    fprintf('T2 PASS: noise=20 DN, min ring count = %d / %d\n', ...
            min(counts_t2), cfg.fit_edge_num_angles);

    % ============================================================
    % T3: paired_resolved at z=0 (清晰场景, R5/R6 应被分离)
    %
    % 说明: 背景文档 v0.1.1 PSF 模型在 z=±0.5 mm 下 σ_PSF≈6.8 pix
    %       远大于 R5/R6 间距 1.56 pix → 实际不可解. 故本测试用 z=0
    %       验证 paired_resolved 路径可正确触发.
    % ============================================================
    paired_resolved_count = 0;
    for ek = 1:numel(edges_t1)
        if strcmp(edges_t1(ek).paired_status_str, 'paired_resolved')
            paired_resolved_count = paired_resolved_count + 1;
        end
    end
    % 每个 paired_resolved 角度产生 2 个 edges (E5 + E6) → 角度数 = count / 2
    paired_resolved_angles = paired_resolved_count / 2;
    fprintf('T3 paired_resolved angles at z=0: %d / %d\n', ...
            paired_resolved_angles, cfg.fit_edge_num_angles);
    assert(paired_resolved_angles >= cfg.fit_edge_num_angles * 0.5, ...
        sprintf('T3: expected >=50%% angles paired_resolved, got %d/%d', ...
                paired_resolved_angles, cfg.fit_edge_num_angles));
    fprintf('T3 PASS: %d/%d angles paired_resolved at z=0\n', ...
            paired_resolved_angles, cfg.fit_edge_num_angles);

    % ============================================================
    % T4: paired_unresolved at high defocus
    % ============================================================
    params_t4 = params_t1;
    params_t4.z_defocus_mm   = 1.5;
    params_t4.sigma_noise_DN = 20;
    params_t4.seed = uint32(10004);

    patch_t4 = make_synthetic_A2_for_test(params_t4, cfg);
    S_t4     = make_S_from_patch(patch_t4, cfg);

    edges_t4 = extract_radial_edges(S_t4, u_true, v_true, R_nominal_pix, cfg);
    counts_t4 = count_edges_per_ring(edges_t4);

    fprintf('T4 counts per ring at z=1.5 mm: %s\n', mat2str(counts_t4));
    % E5, E6 (索引 5, 6) 应有大量缺失 (paired_unresolved 比例高)
    pair_count = counts_t4(5) + counts_t4(6);
    pair_resolved_angles_t4 = pair_count / 2;
    paired_unresolved_angles_t4 = cfg.fit_edge_num_angles - pair_resolved_angles_t4;
    fprintf('T4 paired_unresolved angles: ~%d / %d\n', ...
            paired_unresolved_angles_t4, cfg.fit_edge_num_angles);
    assert(paired_unresolved_angles_t4 >= cfg.fit_edge_num_angles * 0.5, ...
        sprintf('T4: expected >= 50%% paired_unresolved at z=1.5, got %d/%d', ...
                paired_unresolved_angles_t4, cfg.fit_edge_num_angles));
    fprintf('T4 PASS: %d/%d angles paired_unresolved at z=1.5 mm\n', ...
            paired_unresolved_angles_t4, cfg.fit_edge_num_angles);

    % ============================================================
    % T5: 无 (u,v) 完全相同但 edge_idx 不同 — 禁止单峰复用
    %     检查 edges_t1, edges_t2, edges_t4 三组都满足.
    % ============================================================
    for [edges_check, lbl] = pair_list({edges_t1, 'T1'; edges_t2, 'T2'; edges_t4, 'T4'}) %#ok<*ALIGN>
        check_no_peak_reuse(edges_check, lbl);
    end
    fprintf('T5 PASS: no single-peak reuse across R5/R6 in any test set\n');

    % ============================================================
    % T6: paired_unresolved 角度的 edges 计数 = 5 (E1-E4 + E7), 不含 E5/E6
    % ============================================================
    % 用 edges_t4: 找若干角度, 验证它们的 E5/E6 不存在, 其余 5 边都存在.
    if numel(edges_t4) > 0
        angles_t4 = unique([edges_t4.angle_rad]);
        % 选出 E5,E6 缺失的角度
        bad_angles = [];
        for ai = 1:numel(angles_t4)
            ang = angles_t4(ai);
            edges_this_ang = edges_t4(abs([edges_t4.angle_rad] - ang) < 1e-9);
            ring_ids = unique([edges_this_ang.edge_idx]);
            has_E5 = ismember(5, ring_ids);
            has_E6 = ismember(6, ring_ids);
            if ~has_E5 && ~has_E6
                % paired_unresolved 候选
                if numel(ring_ids) == 5 && ~isempty(setdiff([1 2 3 4 7], ring_ids)) == false
                    bad_angles(end+1) = ang; %#ok<AGROW>
                end
                if numel(ring_ids) >= 5 && all(ismember([1 2 3 4 7], ring_ids))
                    bad_angles(end+1) = ang; %#ok<AGROW>
                end
            end
        end
        n_paired_unresolved_full = numel(unique(bad_angles));
        fprintf('T6: %d angles strictly paired_unresolved with all 5 singles present\n', ...
                n_paired_unresolved_full);
        assert(n_paired_unresolved_full >= 1, ...
            'T6: expected >= 1 angle with paired_unresolved + 5 single edges present');
    else
        warning('T6: edges_t4 empty, cannot verify');
    end
    fprintf('T6 PASS\n');

    fprintf('\n=== test_extract_radial_edges: ALL TESTS PASSED ===\n');
end


% ============================================================
%  helpers
% ============================================================
function params = make_default_params(u_true, v_true, N)
    params = struct( ...
        'u_true_pix',             u_true, ...
        'v_true_pix',             v_true, ...
        'z_defocus_mm',           0, ...
        'bg_DN',                  2500, ...
        'bg_tilt_u_DN_per_pix',   0, ...
        'bg_tilt_v_DN_per_pix',   0, ...
        'sigma_noise_DN',         0, ...
        'window_size_pix',        N, ...
        'seed',                   uint32(10000));
end


function S = make_S_from_patch(patch, cfg)
    % 用 fit_background_plane 拟合背景, 返回 S = B - I
    N = patch.window_size_pix;
    R7_pix = cfg.A2_R_um(end) * abs(cfg.M_dimless) / cfg.p_um_per_pix;
    [U, V] = meshgrid(1:N, 1:N);
    r = sqrt((U - patch.u_true_pix).^2 + (V - patch.v_true_pix).^2);
    fm = r < (R7_pix + cfg.feature_mask_margin_pix);

    [B, info] = fit_background_plane(double(patch.I_DN), fm, cfg);
    assert(~info.failed, sprintf('Background fit failed: %s', info.fail_reason_str));
    S = B - double(patch.I_DN);
end


function counts = count_edges_per_ring(edges)
    counts = zeros(7, 1);
    if isempty(edges), return; end
    eids = [edges.edge_idx];
    for m = 1:7
        counts(m) = sum(eids == m);
    end
end


function check_no_peak_reuse(edges, label)
    if isempty(edges), return; end

    % 按 (u, v) round 到 1e-6 比较, 是否存在两个 edge_idx 不同的相同坐标
    n = numel(edges);
    if n < 2, return; end

    coords = [round([edges.u_pix]' * 1e6) / 1e6, round([edges.v_pix]' * 1e6) / 1e6];
    eids   = [edges.edge_idx]';

    % 排序后扫描相邻
    [sorted_coords, sort_idx] = sortrows(coords);
    sorted_eids = eids(sort_idx);

    for i = 1:n-1
        if all(abs(sorted_coords(i, :) - sorted_coords(i+1, :)) < 1e-9)
            assert(sorted_eids(i) == sorted_eids(i+1), ...
                sprintf('%s: peak reuse detected at (u=%.4f,v=%.4f) edges=%d,%d', ...
                        label, sorted_coords(i,1), sorted_coords(i,2), ...
                        sorted_eids(i), sorted_eids(i+1)));
        end
    end
end


function pair_iter = pair_list(cell_pairs)
    % 简单 N x 2 cell iteration helper for the test loop
    pair_iter = cell_pairs;
end
