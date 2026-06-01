function plot_pattern_summary_table(results, truth, output_dir)
% plot_pattern_summary_table  多 pattern 远心度反算结果汇总 + 详尽 report
%
% 设计意图:
%   run_end_to_end_demo 跑完 N 个 (pattern, field) 后, 调本函数生成顶层汇总.
%   汇总分两类产物:
%     (1) 机读: CSV / 短 MD 表, 一行一 pattern (供后处理/Excel)
%     (2) 人读: report.md 详尽文档 (4 节: 真值, 反算汇总, per-pattern QC 诊断, 输出清单+图解读)
%   外加两张 bar chart (θ vs truth + |Δθ|).
%
% 子模块分工:
%   collect_fields       从 results cell 抽出各列 (theta, σ, qc, ...)
%   write_csv            写机读 CSV
%   write_short_md       写 Markdown 短表
%   write_full_report    写综合 report.md (含 §1 truth, §2 recovery,
%                                            §3 per-pattern QC, §4 文件+图解读)
%
% 输入:
%   results        cell array {1xN}, 每元素是 run_pattern_telecentricity 输出
%   truth          struct, 共享真值 (用于计算 err_x = θ_rec - truth_x)
%   output_dir     char, 顶层输出目录 (本函数直接在此目录下产文件)
%
% 产物 (全部在 output_dir 下):
%   summary_table.csv         结构化数据, 一行一 pattern (字段见 write_csv)
%   summary_table.md          Markdown 短表
%   summary_theta_xy.png      bar chart: 各 pattern 反算 θ_x/θ_y vs truth (红虚线)
%   summary_theta_err.png     bar chart: |θ_rec - θ_truth| 误差柱
%   report.md                 综合报告 (含 QC 诊断 + 文件清单 + 图解读手册)

    if ~exist(output_dir, 'dir'), mkdir(output_dir); end

    N = numel(results);
    truth_x = truth.theta_x_obj_truth_mrad;
    truth_y = truth.theta_y_obj_truth_mrad;

    % --- 收集每 pattern 字段 ---
    [pat_names, theta_x_rec, theta_y_rec, sigma_x, sigma_y, U_k2, ...
     rms_resid_u, rms_resid_v, qc_pass, qc_reason, verdict, window_pix, ...
     field_u_arr, field_v_arr] = collect_fields(results, N);

    err_x = theta_x_rec - truth_x;
    err_y = theta_y_rec - truth_y;

    % --- CSV ---
    write_csv(fullfile(output_dir, 'summary_table.csv'), ...
        pat_names, field_u_arr, field_v_arr, window_pix, ...
        truth_x, truth_y, theta_x_rec, theta_y_rec, err_x, err_y, ...
        sigma_x, sigma_y, U_k2, rms_resid_u, rms_resid_v, ...
        qc_pass, verdict, qc_reason);

    % --- 短表 Markdown ---
    write_short_md(fullfile(output_dir, 'summary_table.md'), ...
        pat_names, field_u_arr, field_v_arr, window_pix, truth_x, truth_y, ...
        theta_x_rec, theta_y_rec, err_x, err_y, sigma_x, sigma_y, U_k2, ...
        rms_resid_u, qc_pass, verdict);

    % --- 综合 report.md (含 qc 诊断 + 图解读) ---
    write_full_report(fullfile(output_dir, 'report.md'), ...
        results, truth, pat_names, theta_x_rec, theta_y_rec, ...
        sigma_x, sigma_y, U_k2, qc_pass, qc_reason, verdict, output_dir);

    % --- 图 1: 反算 θ vs truth ---
    fig = figure('Visible', 'off', 'Position', [100, 100, 900, 400]);
    subplot(1, 2, 1);
    bar(theta_x_rec); hold on;
    yline(truth_x, 'r--', 'LineWidth', 1.4, ...
          'Label', sprintf('truth = %.3f', truth_x));
    set(gca, 'XTick', 1:N, 'XTickLabel', pat_names);
    ylabel('\theta_x recovered (mrad)');
    title('Per-pattern \theta_x recovery');
    grid on;

    subplot(1, 2, 2);
    bar(theta_y_rec); hold on;
    yline(truth_y, 'r--', 'LineWidth', 1.4, ...
          'Label', sprintf('truth = %.3f', truth_y));
    set(gca, 'XTick', 1:N, 'XTickLabel', pat_names);
    ylabel('\theta_y recovered (mrad)');
    title('Per-pattern \theta_y recovery');
    grid on;
    saveas(fig, fullfile(output_dir, 'summary_theta_xy.png'));
    close(fig);

    % --- 图 2: |Δθ| 误差 ---
    fig = figure('Visible', 'off', 'Position', [100, 100, 900, 360]);
    err_mag = hypot(err_x, err_y);
    bar(err_mag);
    set(gca, 'XTick', 1:N, 'XTickLabel', pat_names);
    ylabel('|\theta_{rec} - \theta_{truth}| (mrad)');
    title('Per-pattern recovery error magnitude');
    grid on;
    saveas(fig, fullfile(output_dir, 'summary_theta_err.png'));
    close(fig);
end


% ====================================================================
function [pat_names, theta_x_rec, theta_y_rec, sigma_x, sigma_y, U_k2, ...
          rms_resid_u, rms_resid_v, qc_pass, qc_reason, verdict, window_pix, ...
          field_u_arr, field_v_arr] = collect_fields(results, N)
    pat_names   = cell(1, N);
    theta_x_rec = nan(1, N);
    theta_y_rec = nan(1, N);
    sigma_x     = nan(1, N);
    sigma_y     = nan(1, N);
    U_k2        = nan(1, N);
    rms_resid_u = nan(1, N);
    rms_resid_v = nan(1, N);
    qc_pass     = false(1, N);
    qc_reason   = cell(1, N);
    verdict     = cell(1, N);
    window_pix  = nan(1, N);
    field_u_arr = nan(1, N);
    field_v_arr = nan(1, N);

    for k = 1:N
        r = results{k};
        pat_names{k}    = r.pattern_name;
        qc_pass(k)      = logical(r.qc_pass);
        qc_reason{k}    = r.qc_reason;
        verdict{k}      = r.verdict_str;
        window_pix(k)   = r.window_pix;
        field_u_arr(k)  = r.field_uv.u_sensor_pix;
        field_v_arr(k)  = r.field_uv.v_sensor_pix;

        if r.qc_pass
            theta_x_rec(k) = r.theta_x_recovered_mrad;
            theta_y_rec(k) = r.theta_y_recovered_mrad;
            sigma_x(k)     = r.sigma_theta_x_mrad;
            sigma_y(k)     = r.sigma_theta_y_mrad;
            if ~isempty(r.summary) && isstruct(r.summary)
                if isfield(r.summary, 'U_raw_k2_mrad')
                    U_k2(k) = r.summary.U_raw_k2_mrad;
                end
            end
            if ~isempty(r.all_fres)
                rms_resid_u(k) = r.all_fres(1).rms_resid_u_pix;
                rms_resid_v(k) = r.all_fres(1).rms_resid_v_pix;
            end
        end
    end
end


function write_csv(path, pat_names, fu, fv, wp, tx, ty, tx_r, ty_r, ...
                   ex, ey, sx, sy, U, ru, rv, qc, vrd, qr)
    fid = fopen(path, 'w');
    if fid < 0, return; end
    fprintf(fid, ['pattern,field_u_pix,field_v_pix,window_pix,', ...
                  'theta_x_truth_mrad,theta_y_truth_mrad,', ...
                  'theta_x_rec_mrad,theta_y_rec_mrad,', ...
                  'err_theta_x_mrad,err_theta_y_mrad,', ...
                  'sigma_theta_x_mrad,sigma_theta_y_mrad,', ...
                  'U_k2_mrad,rms_resid_u_pix,rms_resid_v_pix,', ...
                  'qc_pass,verdict,qc_reason\n']);
    for k = 1:numel(pat_names)
        fprintf(fid, '%s,%.2f,%.2f,%d,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%d,%s,%s\n', ...
            pat_names{k}, fu(k), fv(k), wp(k), tx, ty, ...
            tx_r(k), ty_r(k), ex(k), ey(k), sx(k), sy(k), U(k), ...
            ru(k), rv(k), double(qc(k)), vrd{k}, qr{k});
    end
    fclose(fid);
end


function write_short_md(path, pat_names, fu, fv, wp, tx, ty, tx_r, ty_r, ...
                        ex, ey, sx, sy, U, ru, qc, vrd)
    fid = fopen(path, 'w');
    if fid < 0, return; end
    fprintf(fid, '# Multi-pattern Telecentricity Recovery Summary\n\n');
    fprintf(fid, '**Truth**: θ_x = %.4f mrad, θ_y = %.4f mrad\n\n', tx, ty);
    fprintf(fid, '| pattern | field (u,v) | window | θ_x_rec | θ_y_rec | err θ_x | err θ_y | σ_θ_x | σ_θ_y | U_k2 | rms_u | qc | verdict |\n');
    fprintf(fid, '|---|---|---|---|---|---|---|---|---|---|---|---|---|\n');
    for k = 1:numel(pat_names)
        fprintf(fid, '| %s | (%.0f,%.0f) | %d | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n', ...
            pat_names{k}, fu(k), fv(k), wp(k), ...
            num_str(tx_r(k)), num_str(ty_r(k)), ...
            num_str(ex(k)), num_str(ey(k)), ...
            num_str(sx(k)), num_str(sy(k)), num_str(U(k)), num_str(ru(k)), ...
            ternary(qc(k),'PASS','FAIL'), vrd{k});
    end
    fclose(fid);
end


function write_full_report(path, results, truth, pat_names, ...
        theta_x_rec, theta_y_rec, sigma_x, sigma_y, U_k2, ...
        qc_pass, qc_reason, verdict, output_dir)

    fid = fopen(path, 'w');
    if fid < 0, return; end
    N = numel(results);

    fprintf(fid, '# Multi-pattern Telecentricity — Detailed Report\n\n');
    fprintf(fid, '**Generated**: %s\n\n', char(datetime('now')));
    fprintf(fid, '**Output directory**: `%s`\n\n', output_dir);

    % ---- 1. 真值 ----
    fprintf(fid, '## 1. Injected Truth\n\n');
    fprintf(fid, '- θ_x_obj_truth = **%.4f mrad**\n', truth.theta_x_obj_truth_mrad);
    fprintf(fid, '- θ_y_obj_truth = **%.4f mrad**\n', truth.theta_y_obj_truth_mrad);
    if isfield(truth, 'stage_apparent_x_mrad')
        fprintf(fid, '- stage_apparent (x, y) = (%.4f, %.4f) mrad\n', ...
            truth.stage_apparent_x_mrad, truth.stage_apparent_y_mrad);
    end
    fprintf(fid, '\n9 patterns share the same truth; each (pattern, field_point) is\n');
    fprintf(fid, 'recovered independently (isolated simulation, no neighbor crosstalk).\n\n');

    % ---- 2. PASS/FAIL 概览 ----
    fprintf(fid, '## 2. Recovery Summary\n\n');
    n_pass = sum(qc_pass);
    fprintf(fid, '%d / %d patterns recovered θ successfully.\n\n', n_pass, N);

    fprintf(fid, '| pattern | θ_x_rec | θ_y_rec | |Δθ| | σ_θ_x | σ_θ_y | U_k2 | verdict |\n');
    fprintf(fid, '|---|---|---|---|---|---|---|---|\n');
    for k = 1:N
        if qc_pass(k)
            dmag = hypot(theta_x_rec(k) - truth.theta_x_obj_truth_mrad, ...
                         theta_y_rec(k) - truth.theta_y_obj_truth_mrad);
        else
            dmag = NaN;
        end
        fprintf(fid, '| **%s** | %s | %s | %s | %s | %s | %s | %s |\n', ...
            pat_names{k}, num_str(theta_x_rec(k)), num_str(theta_y_rec(k)), ...
            num_str(dmag), num_str(sigma_x(k)), num_str(sigma_y(k)), ...
            num_str(U_k2(k)), ifelse(isempty(verdict{k}), '—', verdict{k}));
    end

    % ---- 3. Per-pattern QC 诊断 ----
    fprintf(fid, '\n## 3. Per-pattern QC Diagnostics\n\n');
    fprintf(fid, 'For each pattern, this section shows per-z frame QC rates and the\n');
    fprintf(fid, 'reason(s) frames failed. **Failing at large |z| is expected** for\n');
    fprintf(fid, 'smaller patterns (A3/A4/B-family) because PSF σ grows with |z| and\n');
    fprintf(fid, 'eventually exceeds the smallest feature spacing.\n\n');

    for k = 1:N
        r = results{k};
        fprintf(fid, '### %s\n\n', r.pattern_name);
        fprintf(fid, '- window_pix = %d, window_info: feature_extent=%.1f pix, psf@z_max=%.1f pix\n', ...
            r.window_pix, r.window_info.feature_extent_pix, r.window_info.psf_extent_pix);
        if r.qc_pass
            fprintf(fid, '- **RESULT**: PASS, θ_x=%.4f, θ_y=%.4f mrad\n', ...
                r.theta_x_recovered_mrad, r.theta_y_recovered_mrad);
        else
            fprintf(fid, '- **RESULT**: FAIL — %s\n', r.qc_reason);
        end

        % per-z 表
        d = r.diagnostics;
        if isfield(d, 'z_list_mm') && ~isempty(d.z_list_mm)
            fprintf(fid, '\n| z (mm) | frame qc_pass rate | zres qc | failure modes |\n');
            fprintf(fid, '|---|---|---|---|\n');
            for iz = 1:numel(d.z_list_mm)
                reasons = d.per_z_reasons{iz};
                reasons = reasons(~strcmp(reasons, 'ok') ...
                              & ~strcmp(reasons, 'ok_degraded_R7_only') ...
                              & ~strcmp(reasons, 'ok_degraded_unresolved_pair'));
                if isempty(reasons)
                    reasons_str = '—';
                else
                    reasons_str = strjoin(reasons, '; ');
                end
                fprintf(fid, '| %+.2f | %.0f%% | %s | %s |\n', ...
                    d.z_list_mm(iz), 100 * d.per_z_qc_rate(iz), ...
                    ternary(d.per_z_zres_pass(iz), 'PASS', 'FAIL'), ...
                    reasons_str);
            end
            fprintf(fid, '\n');
        end

        % qc reason 频次
        if isfield(d, 'qc_reason_counts') && ~isempty(fieldnames(d.qc_reason_counts))
            fprintf(fid, 'Frame-level QC reason counts:\n');
            fn = fieldnames(d.qc_reason_counts);
            for j = 1:numel(fn)
                fprintf(fid, '- `%s` × %d\n', fn{j}, d.qc_reason_counts.(fn{j}));
            end
            fprintf(fid, '\n');
        end
    end

    % ---- 4. 输出文件清单 + 图解读 ----
    fprintf(fid, '## 4. Output Files & Figure Guide\n\n');
    fprintf(fid, 'Top-level files (this directory):\n\n');
    fprintf(fid, '| file | content |\n|---|---|\n');
    fprintf(fid, '| `report.md`              | This report. |\n');
    fprintf(fid, '| `summary_table.csv`      | One row per pattern, machine-readable. |\n');
    fprintf(fid, '| `summary_table.md`       | Same as CSV, formatted as Markdown table. |\n');
    fprintf(fid, '| `summary_theta_xy.png`   | Bar chart: per-pattern θ_x / θ_y vs injected truth. |\n');
    fprintf(fid, '| `summary_theta_err.png`  | Bar chart: \\|θ_rec − θ_truth\\| magnitude. |\n');
    fprintf(fid, '| `final.mat`              | MAT dump of the `final` struct (all results + truth). |\n\n');

    fprintf(fid, 'Per-pattern subdirectory `per_pattern_<name>/`:\n\n');
    fprintf(fid, '| file | content |\n|---|---|\n');
    fprintf(fid, '| `res.mat`                      | Full `res` struct: fres / summary / diagnostics. |\n');
    fprintf(fid, '| `uz_vz.png`                    | u_c(z) and v_c(z) measured + WLS line fit. Slope k → θ. |\n');
    fprintf(fid, '| `residuals.png`                | Residual u_c − u_fit / v_c − v_fit vs z; check for systematic curvature. |\n');
    fprintf(fid, '| `budget.png`                   | Pie/bar of uncertainty budget (fit / repeat / runout / dataset). |\n');
    fprintf(fid, '| `sigma_centroid_vs_z.png`      | σ_repeat / σ_fit / σ_gate of centroid u, v vs z. |\n');
    fprintf(fid, '| `simulation/sim_*.png`         | Raw simulated patch image (one per saved z). |\n');
    fprintf(fid, '| `overlay/ovl_*.png`            | Same patch + fit center crosshair + nominal feature outline. |\n\n');

    fprintf(fid, '### How to read the figures\n\n');
    fprintf(fid, '**`uz_vz.png`** — measured fitted centers (markers) and WLS line\n');
    fprintf(fid, 'through them (line). Slope = telecentricity in pix/mm, converted to\n');
    fprintf(fid, 'mrad via cfg.p_um_per_pix / cfg.M_dimless. If markers form a clean\n');
    fprintf(fid, 'straight line, telecentricity is well-recovered. Bowing or scatter →\n');
    fprintf(fid, 'PSF / feature interaction breaking down at large \\|z\\|.\n\n');

    fprintf(fid, '**`residuals.png`** — residual = (fitted − WLS_predicted) per z.\n');
    fprintf(fid, 'Should be flat near zero (within σ). Systematic curvature (e.g., U-shape)\n');
    fprintf(fid, 'indicates a sub-pixel bias dependent on PSF blur.\n\n');

    fprintf(fid, '**`budget.png`** — variance contribution of each uncertainty source.\n');
    fprintf(fid, 'If `fit` dominates: limited by per-frame algorithm precision (need more\n');
    fprintf(fid, 'frames or better SNR). If `runout` dominates: stage stability is the\n');
    fprintf(fid, 'bottleneck. If `dataset` dominates: z-range is too narrow.\n\n');

    fprintf(fid, '**`sigma_centroid_vs_z.png`** — σ_repeat (cross-frame std) vs σ_fit\n');
    fprintf(fid, '(algo-reported precision) vs σ_gate (max of two, used by WLS). All\n');
    fprintf(fid, 'three should be of the same order. σ_repeat ≫ σ_fit means the algorithm\n');
    fprintf(fid, 'underestimates its own noise. σ_gate grows rapidly with \\|z\\| because\n');
    fprintf(fid, 'PSF blur degrades edge fitting.\n\n');

    fprintf(fid, '**`overlay/ovl_*.png`** — visual sanity check. The green/red crosshair\n');
    fprintf(fid, '(green=PASS, red=FAIL) should land on the geometric center of the\n');
    fprintf(fid, 'dashed yellow nominal feature outline. Title shows z, qc_reason, σ_u, σ_v.\n\n');

    fprintf(fid, '**`simulation/sim_*.png`** — raw simulated patch (no overlay). Useful\n');
    fprintf(fid, 'for verifying simulator output: PSF σ scaling with z, noise level, bg DN.\n');

    fclose(fid);
end


function s = num_str(x)
    if isnan(x), s = '—'; else, s = sprintf('%.4f', x); end
end

function s = ternary(cond, a, b)
    if cond, s = a; else, s = b; end
end

function s = ifelse(cond, a, b)
    if cond, s = a; else, s = b; end
end
