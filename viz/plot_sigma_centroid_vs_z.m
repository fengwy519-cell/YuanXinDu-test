function plot_sigma_centroid_vs_z(all_zres, pattern_name, output_path)
% plot_sigma_centroid_vs_z - 单 pattern 的质心不确定度 vs z 曲线
%
% 输入 all_zres: per_zpoint 输出的 struct array, 每个 z 一个元素, 含:
%   .z_nominal_mm
%   .sigma_u_mean_repeat_pix    跨 N 帧 std(u_c) / sqrt(N) — 重复性
%   .sigma_v_mean_repeat_pix
%   .sigma_u_mean_fit_pix       N 帧 algo-σ 的均值 / sqrt(N) — 算法内部
%   .sigma_v_mean_fit_pix
%   .sigma_u_mean_gate_pix      max(repeat, fit) — WLS 用作 σ
%   .sigma_v_mean_gate_pix
%   .qc_pass
%
% 输出:
%   <output_path>.png   两子图: σ_u 和 σ_v 各一个, 实/虚线区分 repeat/fit/gate
%
% 读图说明:
%   - σ_repeat: 跨帧重复性, 反映系统/噪声波动. 越小越稳.
%   - σ_fit:    算法内部估计 σ. 反映算法对该帧噪声的"自信度".
%   - σ_gate:   WLS 实际用的 σ = max(σ_repeat, σ_fit). 远心度 σ_θ 由它决定.
%   - σ_repeat ≫ σ_fit: 算法过于自信, 实际波动比预期大 (模型不匹配/系统漂移)
%   - σ_repeat ≪ σ_fit: 算法过于保守 (一般无害, σ_gate 还是大)

    if isempty(all_zres)
        return;
    end

    z   = arrayfun(@(s) s.z_nominal_mm, all_zres);
    qc  = arrayfun(@(s) double(s.qc_pass), all_zres);

    sig_u_rep  = arrayfun(@(s) s.sigma_u_mean_repeat_pix, all_zres);
    sig_v_rep  = arrayfun(@(s) s.sigma_v_mean_repeat_pix, all_zres);
    sig_u_fit  = arrayfun(@(s) s.sigma_u_mean_fit_pix,    all_zres);
    sig_v_fit  = arrayfun(@(s) s.sigma_v_mean_fit_pix,    all_zres);
    sig_u_gate = arrayfun(@(s) s.sigma_u_mean_gate_pix,   all_zres);
    sig_v_gate = arrayfun(@(s) s.sigma_v_mean_gate_pix,   all_zres);

    fig = figure('Visible', 'off', 'Position', [100, 100, 1100, 460]);

    subplot(1, 2, 1); hold on;
    plot(z, sig_u_rep,  'o-', 'LineWidth', 1.4, 'DisplayName', '\sigma_{repeat}');
    plot(z, sig_u_fit,  's--', 'LineWidth', 1.2, 'DisplayName', '\sigma_{fit}');
    plot(z, sig_u_gate, 'd-',  'LineWidth', 1.6, 'Color', [0.9, 0.2, 0.2], ...
         'DisplayName', '\sigma_{gate} (used by WLS)');
    fail_idx = find(qc == 0);
    if ~isempty(fail_idx)
        plot(z(fail_idx), sig_u_gate(fail_idx), 'kx', 'MarkerSize', 14, ...
             'LineWidth', 2, 'HandleVisibility', 'off');
        text(z(fail_idx(1)), sig_u_gate(fail_idx(1)), '  QC fail', ...
             'Color', 'k');
    end
    set(gca, 'YScale', 'log');
    xlabel('z (mm)'); ylabel('\sigma_u (pix, log)');
    title(sprintf('%s : σ_{centroid,u} vs z', pattern_name), 'Interpreter', 'none');
    legend('Location', 'best'); grid on;

    subplot(1, 2, 2); hold on;
    plot(z, sig_v_rep,  'o-', 'LineWidth', 1.4, 'DisplayName', '\sigma_{repeat}');
    plot(z, sig_v_fit,  's--', 'LineWidth', 1.2, 'DisplayName', '\sigma_{fit}');
    plot(z, sig_v_gate, 'd-',  'LineWidth', 1.6, 'Color', [0.9, 0.2, 0.2], ...
         'DisplayName', '\sigma_{gate} (used by WLS)');
    if ~isempty(fail_idx)
        plot(z(fail_idx), sig_v_gate(fail_idx), 'kx', 'MarkerSize', 14, ...
             'LineWidth', 2, 'HandleVisibility', 'off');
    end
    set(gca, 'YScale', 'log');
    xlabel('z (mm)'); ylabel('\sigma_v (pix, log)');
    title(sprintf('%s : σ_{centroid,v} vs z', pattern_name), 'Interpreter', 'none');
    legend('Location', 'best'); grid on;

    saveas(fig, output_path);
    close(fig);
end
