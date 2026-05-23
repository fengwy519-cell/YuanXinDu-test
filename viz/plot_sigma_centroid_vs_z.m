function plot_sigma_centroid_vs_z(all_zres, pattern_name, output_path)
% plot_sigma_centroid_vs_z  单 pattern 的质心不确定度 vs z 曲线 (两子图: u/v)
%
% 用途:
%   远心度反算流水线把 σ_centroid (质心拟合不确定度) 隐式包到 σ_θ. 本图
%   把 σ_centroid(z) 显式画出, 用于:
%     (1) 看哪个 z 处算法不稳 (σ 暴涨 → 该 z 点不可信)
%     (2) 对比 σ_repeat vs σ_fit, 判断算法 σ 估计是否合理
%     (3) qc fail 的 z 用黑 × 标出 (zres.qc_pass=false)
%
% 输入:
%   all_zres       per_zpoint 输出的 struct array, 每个 z 一个元素. 用到字段:
%     .z_nominal_mm                标量, z 离焦量 (mm)
%     .sigma_u_mean_repeat_pix     跨 N 帧 std(u_c) / sqrt(N), 反映重复性
%     .sigma_v_mean_repeat_pix
%     .sigma_u_mean_fit_pix        N 帧的算法自报 σ_center_u 均值 / sqrt(N)
%     .sigma_v_mean_fit_pix
%     .sigma_u_mean_gate_pix       max(σ_repeat, σ_fit), WLS 实际入参
%     .sigma_v_mean_gate_pix
%     .qc_pass                     logical, false 时该 z 不入 WLS
%   pattern_name   char, 标题用 (e.g. 'A2')
%   output_path    char, 输出 PNG 绝对路径
%
% 读图速查:
%   σ_repeat ≈ σ_fit         → 算法 σ 估计合理 (理想)
%   σ_repeat ≫ σ_fit         → 算法过于自信, 实际波动比预期大
%                              (模型不匹配 / 仿真器有未建模随机源)
%   σ_repeat ≪ σ_fit         → 算法过于保守, σ_gate 仍取 σ_fit (无害)
%   σ_gate 在大 |z| 处暴涨    → PSF 糊化导致边缘检测不稳 (物理限制)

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
