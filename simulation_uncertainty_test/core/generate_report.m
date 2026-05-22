function report_path = generate_report(stats_table, all_frame_sets, test_cfg, output_dir)
% generate_report  生成 5.1.5 准入 + V0–V3 + N_required 综合 Markdown 报告.
%
%   report_path = generate_report(stats_table, all_frame_sets, test_cfg, output_dir)
%
% 输入:
%   stats_table     table, 来自 compute_statistics (含 N_required/criterion_pass)
%   all_frame_sets  cell array, 来自 simulate_frame_set (报告 z=0 单帧 baseline)
%   test_cfg        struct, 含 criterion_sigma_mean_pix
%   output_dir      char, 输出目录
%
% 输出:
%   report_path     char, 写入的 report.md 路径
%
% 报告四节:
%   A. 5.1.5 准入判据 (σ_mean ≤ criterion, 主要在 z=0 报)
%   B. 每个 z 的 N_required(z) 表 + 总体结论
%   C. V0–V3 验收级别符合性
%   D. 整体 OVERALL 判定
%
% 设计:
%   - 报告基于 stats_table 中 N = max(N_frames_list) 的行作为 s_u 最佳估计
%   - 单帧 std s_u 的相对估计误差 ≈ 1/√(2N-2), N=100 时 ≈ 7%
%   - V0–V3 阈值硬编码, 与 PROJECT_BACKGROUND §10 一致, 不可被 cfg 覆盖
%   - 整体 verdict 用 "PASS @ N_frame ≥ N_max_required for z ∈ [z_lo, z_hi]" 表达

    criterion = test_cfg.criterion_sigma_mean_pix;
    N_max     = test_cfg.N_max;

    report_path = fullfile(output_dir, 'report.md');
    fid = fopen(report_path, 'w');
    if fid < 0
        warning('generate_report:cannot_open', 'cannot write %s', report_path);
        report_path = '';
        return;
    end
    cleanupObj = onCleanup(@() fclose(fid));

    % ===== Header =====
    fprintf(fid, '# Simulation Uncertainty Test — Compliance Report\n\n');
    fprintf(fid, '- timestamp: %s\n', char(datetime('now')));
    fprintf(fid, '- criterion (5.1.5): σ_mean ≤ **%.4f pix** (test_cfg.criterion_sigma_mean_pix)\n', criterion);
    fprintf(fid, '- N_static (max N in test): **%d frames**\n', N_max);
    fprintf(fid, '- z list: [%s] mm  (%d points)\n', ...
        strjoin(arrayfun(@(x) sprintf('%+.2f', x), test_cfg.z_list_mm, ...
        'UniformOutput', false), ', '), numel(test_cfg.z_list_mm));
    fprintf(fid, '- enable_tier2: %d\n', test_cfg.enable_tier2);
    fprintf(fid, '\n> 说明: 本模块为**仿真**测试, s_u 仅反映算法 + 模拟噪声/PSF, ');
    fprintf(fid, '不含真实相机 PRNU/DSNU/温漂. 5.1.5 实测预测试仍需在硬件上执行.\n\n');

    % ===== A. 5.1.5 准入判据 (z=0) =====
    fprintf(fid, '## A. 5.1.5 准入判据 (σ_mean ≤ %.4f pix @ z=0)\n\n', criterion);
    fprintf(fid, '基线: z=0 处用 N_static=%d 帧测得单帧 std `s_u`, ', N_max);
    fprintf(fid, '按目标帧数 N_frame 折算 σ_mean = s_u/√N_frame.\n\n');

    % 找 z=0 行
    [~, iz0] = min(abs([stats_table.z_mm] - 0));
    row_z0 = stats_table(stats_table.z_mm == stats_table.z_mm(iz0) & ...
                         stats_table.N_frames == N_max, :);

    if isempty(row_z0)
        fprintf(fid, '⚠️ z=0 未参与本次测试 (z_list_mm 不含 0), A 节跳过.\n\n');
        s_u_z0 = NaN; s_v_z0 = NaN; pass_z0 = false;
    else
        s_u_z0 = row_z0.sigma_repeat_u_pix(1);
        s_v_z0 = row_z0.sigma_repeat_v_pix(1);
        sm_u_z0 = row_z0.sigma_mean_u_pix(1);
        sm_v_z0 = row_z0.sigma_mean_v_pix(1);

        fprintf(fid, '| 量 | u | v | 备注 |\n|---|---:|---:|---|\n');
        fprintf(fid, '| 单帧 std s | %.5f | %.5f | pix, N_kept=%d 帧 |\n', ...
            s_u_z0, s_v_z0, row_z0.N_kept(1));
        fprintf(fid, '| σ_mean @ N=%d | %.5f | %.5f | pix, = s/√N |\n', ...
            N_max, sm_u_z0, sm_v_z0);

        % 几个常用 N_frame 的折算
        Ns_eval = unique([10, 30, 50, 100]);
        for k = 1:numel(Ns_eval)
            N_eval = Ns_eval(k);
            fprintf(fid, '| σ_mean @ N=%d (folded) | %.5f | %.5f | s/√%d |\n', ...
                N_eval, s_u_z0/sqrt(N_eval), s_v_z0/sqrt(N_eval), N_eval);
        end

        % 判定
        pass_z0 = (sm_u_z0 <= criterion) && (sm_v_z0 <= criterion);
        if pass_z0
            fprintf(fid, '\n**判定: PASS** ✅ σ_mean @ N=%d 已满足 ≤ %.4f pix.\n\n', ...
                N_max, criterion);
        else
            fprintf(fid, '\n**判定: FAIL** ❌ σ_mean @ N=%d 超过 %.4f pix. ', ...
                N_max, criterion);
            fprintf(fid, '建议: 增加帧数至 N ≥ %d (u), %d (v).\n\n', ...
                row_z0.N_required_u(1), row_z0.N_required_v(1));
        end
    end

    % ===== B. 每 z N_required 表 =====
    fprintf(fid, '## B. 每 z 推荐帧数 N_required(z)\n\n');
    fprintf(fid, '为达到 σ_mean ≤ %.4f pix, 各离焦位置所需最小帧数. ', criterion);
    fprintf(fid, 'N_required = ⌈(s_u/criterion)²⌉, s_u 取 N=%d 帧估计.\n\n', N_max);

    % 取 N=N_max 的每 z 一行
    tbl_Nmax = stats_table(stats_table.N_frames == N_max, :);
    tbl_Nmax = sortrows(tbl_Nmax, 'z_mm');

    fprintf(fid, '| z (mm) | s_u | s_v | N_req_u | N_req_v | **N_req_max** | QC pass | Tier-2 |\n');
    fprintf(fid, '|---:|---:|---:|---:|---:|---:|---:|---:|\n');
    for i = 1:height(tbl_Nmax)
        fprintf(fid, '| %+.2f | %.5f | %.5f | %d | %d | **%d** | %.2f | %.2f |\n', ...
            tbl_Nmax.z_mm(i), ...
            tbl_Nmax.sigma_repeat_u_pix(i), tbl_Nmax.sigma_repeat_v_pix(i), ...
            tbl_Nmax.N_required_u(i), tbl_Nmax.N_required_v(i), ...
            tbl_Nmax.N_required_max(i), ...
            tbl_Nmax.qc_pass_rate(i), tbl_Nmax.tier2_trigger_rate(i));
    end

    % 全 z 整体推荐
    N_req_global = max(tbl_Nmax.N_required_max);
    if ~isnan(N_req_global) && N_req_global > 0
        fprintf(fid, '\n**全 z 通吃推荐: N_frame ≥ %d** (覆盖所有 z 中最差档).\n\n', ...
            N_req_global);

        % 若 N_req_global 极大, 建议剔除离群 z
        feasible_mask = tbl_Nmax.N_required_max <= 100;   % 阈值: 实测 N_frame 一般 ≤ 100
        if any(~feasible_mask) && any(feasible_mask)
            z_feasible = tbl_Nmax.z_mm(feasible_mask);
            N_req_feasible = max(tbl_Nmax.N_required_max(feasible_mask));
            fprintf(fid, '> ⚠️ 若实测限制 N_frame ≤ 100, ');
            fprintf(fid, '推荐仅采集 z ∈ [%+.2f, %+.2f] mm 范围, ', ...
                min(z_feasible), max(z_feasible));
            fprintf(fid, 'N_frame ≥ %d 即可.\n\n', N_req_feasible);
        end
    else
        fprintf(fid, '\n⚠️ N_required 全 NaN (可能 N_kept < 2 或 s_u 退化).\n\n');
    end

    % ===== C. V0–V3 验收 =====
    fprintf(fid, '## C. V0–V3 验收级别符合性 (中心精度)\n\n');
    fprintf(fid, '基于 PROJECT_BACKGROUND §10. 误差用 max(rms_error_u, rms_error_v) @ N_max.\n\n');

    fprintf(fid, '| 级别 | 适用 z | 误差上限 | 实测 (max u/v) | QC pass | 结论 |\n');
    fprintf(fid, '|---|---|---:|---:|---:|---|\n');

    % V 级阈值表 (硬编码, 来自 PROJECT_BACKGROUND §10)
    V_levels = struct( ...
        'name',  {'V0', 'V1', 'V2', 'V3'}, ...
        'z_min', { 0,    0,    0.5,  1.5}, ...      % |z| 触发该级所需的最小值
        'z_max', { 0,    0,    0.5,  1.5}, ...
        'err_max_pix', {0.005, 0.02, 0.03, 0.10}, ...
        'desc',  {'z=0,无噪', 'z=0,σ=20', 'z=±0.5', 'z=±1.5'});

    for k = 1:numel(V_levels)
        L = V_levels(k);
        % 找与该级别 z 匹配的行
        if k == 1 || k == 2
            mask = abs(tbl_Nmax.z_mm) < 1e-6;
        else
            mask = abs(abs(tbl_Nmax.z_mm) - L.z_min) < 1e-6;
        end
        if ~any(mask)
            fprintf(fid, '| %s | %s | %.3f | (z 未测) | — | SKIP |\n', ...
                L.name, L.desc, L.err_max_pix);
            continue;
        end
        rows_k = tbl_Nmax(mask, :);
        err_max = max(max(rows_k.rms_error_u_pix), max(rows_k.rms_error_v_pix));
        qc_min  = min(rows_k.qc_pass_rate);
        pass_k = (err_max <= L.err_max_pix);
        verdict_str = 'FAIL';
        if pass_k, verdict_str = 'PASS'; end
        fprintf(fid, '| %s | %s | %.3f | %.5f | %.2f | %s |\n', ...
            L.name, L.desc, L.err_max_pix, err_max, qc_min, verdict_str);
    end

    fprintf(fid, '\n注: 本测试默认 σ_noise=20 DN, 故 V0 严格意义不适用 (V0 要求无噪); ');
    fprintf(fid, 'V0 行作为参考显示.\n\n');

    % ===== D. OVERALL =====
    fprintf(fid, '## D. 整体判定 OVERALL\n\n');

    overall_pass_5_1_5 = pass_z0;
    if overall_pass_5_1_5 && ~isnan(N_req_global) && N_req_global > 0
        N_req_feasible_str = sprintf('%d', N_req_global);
        z_range_str = sprintf('z ∈ [%+.2f, %+.2f] mm', ...
            min(test_cfg.z_list_mm), max(test_cfg.z_list_mm));
        fprintf(fid, '**OVERALL: PASS** ✅\n\n');
        fprintf(fid, '- 5.1.5 准入 @ z=0 满足 (σ_mean ≤ %.4f pix);\n', criterion);
        fprintf(fid, '- 推荐 N_frame ≥ **%s** 覆盖 %s.\n', N_req_feasible_str, z_range_str);
    else
        fprintf(fid, '**OVERALL: FAIL / 受限**\n\n');
        if ~overall_pass_5_1_5
            fprintf(fid, '- 5.1.5 准入 @ z=0 未通过.\n');
        end
        if isnan(N_req_global) || N_req_global <= 0
            fprintf(fid, '- N_required 不可估计 (检查 N_kept).\n');
        elseif N_req_global > 200
            fprintf(fid, '- N_required = %d 帧过大, 见 B 节缩减 z 范围建议.\n', N_req_global);
        end
    end

    fprintf(fid, '\n---\n\n');
    fprintf(fid, '*Generated by simulation_uncertainty_test/core/generate_report.m v1.0*\n');

    fprintf('  saved: %s\n', report_path);
end
