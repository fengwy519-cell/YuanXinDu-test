function stats_table = compute_statistics(all_frame_sets, test_cfg)
% compute_statistics  把每个 z 的原始 frame_set 聚合成 (z, N) 条件统计表.
%
%   stats_table = compute_statistics(all_frame_sets, test_cfg)
%
% 输入:
%   all_frame_sets   cell array, 每个元素是一个 frame_set (见 simulate_frame_set)
%   test_cfg         struct, 来自 config_test
%
% 输出:
%   stats_table      table, 一行 = 一个 (z, N) 条件, 字段含:
%     z_mm, N_frames, N_kept,
%     bias_u_pix, bias_v_pix,
%     rms_error_u_pix, rms_error_v_pix,
%     max_abs_err_u_pix, max_abs_err_v_pix,
%     sigma_fit_u_pix, sigma_fit_v_pix,
%     sigma_repeat_u_pix, sigma_repeat_v_pix,
%     sigma_mean_u_pix, sigma_mean_v_pix,
%     qc_pass_rate, tier2_trigger_rate,
%     n_rings_mean, psf_sigma_pix
%
% 统计口径 (对每个 (z, N) 条件):
%   1. 取该 z 的前 N 帧 (前缀子集, 保证 N=10,30,50 是 N=100 的子集)
%   2. 过滤 qc_pass=true 的帧, N_kept = 通过帧数
%   3. 在 kept 帧上算:
%       bias        = mean(u_c_fit - u_true)
%       rms_error   = sqrt(mean((u_c_fit - u_true)^2))
%       max_abs_err = max(|u_c_fit - u_true|)
%       sigma_fit   = sqrt(mean(sigma_center^2))         算法自报 σ 的 RMS
%       sigma_repeat= std(u_c_fit)                       实际帧间散布 (= 5.1.5 中的 s_u)
%       sigma_mean  = sigma_repeat / sqrt(N_kept)        均值 σ
%   4. 5.1.5 判据所需最小帧数 (默认 criterion = 0.02 pix):
%       N_required_u = ceil((sigma_repeat_u / criterion)^2)
%       即: 若拍 N_required 帧取均值, σ_mean 才能 <= criterion.
%       sigma_repeat ≈ 0 (退化) 时 N_required = 1.
%       N_required_max = max(N_required_u, N_required_v).
%   5. qc_pass_rate = N_kept / N
%      tier2_trigger_rate = sum(tier2_used) / N
%      n_rings_mean = mean(n_rings_detected) (含所有帧, 不过滤)
%      psf_sigma_pix = frame_set.psf_sigma_pix (该 z 下常数)
%
% N_kept < 2 时 sigma_repeat/sigma_mean/N_required 置 NaN (std 退化).

    n_z = numel(all_frame_sets);
    N_list = test_cfg.N_frames_list(:);   % 强制列向量
    n_N = numel(N_list);

    % 5.1.5 准入判据阈值 (默认 0.02 pix, 来自 config_test)
    criterion = test_cfg.criterion_sigma_mean_pix;

    % 总行数 = n_z × n_N
    n_rows = n_z * n_N;

    % 预分配各列 (避免逐行 append 开销)
    z_mm_col              = zeros(n_rows, 1);
    N_frames_col          = zeros(n_rows, 1);
    N_kept_col            = zeros(n_rows, 1);
    bias_u_col            = NaN(n_rows, 1);
    bias_v_col            = NaN(n_rows, 1);
    rms_err_u_col         = NaN(n_rows, 1);
    rms_err_v_col         = NaN(n_rows, 1);
    max_abs_err_u_col     = NaN(n_rows, 1);
    max_abs_err_v_col     = NaN(n_rows, 1);
    sigma_fit_u_col       = NaN(n_rows, 1);
    sigma_fit_v_col       = NaN(n_rows, 1);
    sigma_repeat_u_col    = NaN(n_rows, 1);
    sigma_repeat_v_col    = NaN(n_rows, 1);
    sigma_mean_u_col      = NaN(n_rows, 1);
    sigma_mean_v_col      = NaN(n_rows, 1);
    qc_pass_rate_col      = NaN(n_rows, 1);
    tier2_rate_col        = NaN(n_rows, 1);
    n_rings_mean_col      = NaN(n_rows, 1);
    psf_sigma_pix_col     = NaN(n_rows, 1);
    % 5.1.5 N_required 列 (满足 σ_mean ≤ criterion 所需的最小帧数)
    N_required_u_col      = NaN(n_rows, 1);
    N_required_v_col      = NaN(n_rows, 1);
    N_required_max_col    = NaN(n_rows, 1);
    criterion_pass_col    = false(n_rows, 1);

    %% --- 双层循环: 外层 z, 内层 N ---
    row = 0;
    for iz = 1:n_z
        fs = all_frame_sets{iz};
        for iN = 1:n_N
            row = row + 1;
            N = N_list(iN);

            % 前 N 帧切片 (前缀子集)
            idx = 1:N;
            u_fit_all   = fs.u_c_fitted_pix(idx);
            v_fit_all   = fs.v_c_fitted_pix(idx);
            sigma_u_all = fs.sigma_u_pix(idx);
            sigma_v_all = fs.sigma_v_pix(idx);
            qc_pass     = fs.qc_pass_arr(idx);
            tier2_used  = fs.tier2_used_arr(idx);
            n_rings     = fs.n_rings_arr(idx);

            % 过滤 qc_pass=true
            kept_mask = qc_pass(:) & ~isnan(u_fit_all(:)) & ~isnan(v_fit_all(:));
            N_kept    = sum(kept_mask);

            u_fit_kept   = u_fit_all(kept_mask);
            v_fit_kept   = v_fit_all(kept_mask);
            sigma_u_kept = sigma_u_all(kept_mask);
            sigma_v_kept = sigma_v_all(kept_mask);

            % 误差列 (相对真值)
            e_u = u_fit_kept - fs.u_true_pix;
            e_v = v_fit_kept - fs.v_true_pix;

            % --- 填表 (基础信息) ---
            z_mm_col(row)         = fs.z_mm;
            N_frames_col(row)     = N;
            N_kept_col(row)       = N_kept;
            qc_pass_rate_col(row) = N_kept / N;
            tier2_rate_col(row)   = sum(tier2_used) / N;
            n_rings_mean_col(row) = mean(n_rings);
            psf_sigma_pix_col(row)= fs.psf_sigma_pix;

            if N_kept >= 1
                bias_u_col(row)        = mean(e_u);
                bias_v_col(row)        = mean(e_v);
                rms_err_u_col(row)     = sqrt(mean(e_u.^2));
                rms_err_v_col(row)     = sqrt(mean(e_v.^2));
                max_abs_err_u_col(row) = max(abs(e_u));
                max_abs_err_v_col(row) = max(abs(e_v));
                % 算法自报 σ 的 RMS: 不能简单 mean, 因为 σ 是不确定度
                sigma_fit_u_col(row)   = sqrt(mean(sigma_u_kept.^2));
                sigma_fit_v_col(row)   = sqrt(mean(sigma_v_kept.^2));
            end

            if N_kept >= 2
                % std 在 N_kept=1 时无定义, 至少 2 个才计算
                sigma_repeat_u_col(row) = std(u_fit_kept);
                sigma_repeat_v_col(row) = std(v_fit_kept);
                sigma_mean_u_col(row)   = sigma_repeat_u_col(row) / sqrt(N_kept);
                sigma_mean_v_col(row)   = sigma_repeat_v_col(row) / sqrt(N_kept);

                % --- 5.1.5 N_required: 满足 σ_mean ≤ criterion 所需最小帧数 ---
                % σ_mean = s / √N ≤ criterion ⇒ N ≥ (s / criterion)²
                % s ≈ 0 时 N_required = 1 (理论上一帧就够, 但实际仍建议 ≥ N_frame_min)
                s_u = sigma_repeat_u_col(row);
                s_v = sigma_repeat_v_col(row);
                if criterion > 0
                    N_required_u_col(row) = max(1, ceil((s_u / criterion)^2));
                    N_required_v_col(row) = max(1, ceil((s_v / criterion)^2));
                    N_required_max_col(row) = max(N_required_u_col(row), N_required_v_col(row));
                end

                % 当前 N 是否已满足判据 (用当前 σ_mean 比较)
                criterion_pass_col(row) = ...
                    sigma_mean_u_col(row) <= criterion && ...
                    sigma_mean_v_col(row) <= criterion;
            end
        end
    end

    %% --- 组装 table ---
    stats_table = table( ...
        z_mm_col, N_frames_col, N_kept_col, ...
        bias_u_col, bias_v_col, ...
        rms_err_u_col, rms_err_v_col, ...
        max_abs_err_u_col, max_abs_err_v_col, ...
        sigma_fit_u_col, sigma_fit_v_col, ...
        sigma_repeat_u_col, sigma_repeat_v_col, ...
        sigma_mean_u_col, sigma_mean_v_col, ...
        N_required_u_col, N_required_v_col, N_required_max_col, ...
        criterion_pass_col, ...
        qc_pass_rate_col, tier2_rate_col, ...
        n_rings_mean_col, psf_sigma_pix_col, ...
        'VariableNames', { ...
            'z_mm', 'N_frames', 'N_kept', ...
            'bias_u_pix', 'bias_v_pix', ...
            'rms_error_u_pix', 'rms_error_v_pix', ...
            'max_abs_err_u_pix', 'max_abs_err_v_pix', ...
            'sigma_fit_u_pix', 'sigma_fit_v_pix', ...
            'sigma_repeat_u_pix', 'sigma_repeat_v_pix', ...
            'sigma_mean_u_pix', 'sigma_mean_v_pix', ...
            'N_required_u', 'N_required_v', 'N_required_max', ...
            'criterion_pass', ...
            'qc_pass_rate', 'tier2_trigger_rate', ...
            'n_rings_mean', 'psf_sigma_pix'});
end
