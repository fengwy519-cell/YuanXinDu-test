function final = demo_telecentricity_0p2mrad(theta_x_mrad, theta_y_mrad, output_dir_base)
% demo_telecentricity_0p2mrad  注入指定远心角, 仿真 + 拟合 + 全流程可视化演示.
%
%   demo_telecentricity_0p2mrad()                     % 默认: theta_x=0.20, theta_y=0.00 mrad
%   demo_telecentricity_0p2mrad(0.20, 0.00)
%   demo_telecentricity_0p2mrad(0.20, 0.00, 'output')
%
% 输出目录结构 (<output>/demo_0p2mrad/):
%   01_synthetic/
%     z{i}_raw.png        各 z 点第 1 帧原始图象 (8-bit 灰度, 无坐标轴)
%     z{i}_annot.png      同帧带质心 + 理论环叠加的标注图
%   02_fit_diagnostics/
%     edge_detect_z0.png  z=0 mm 边缘检测可视化 (720 角度检测点按环上色)
%     centroid_traj.png   u-v 平面质心轨迹 (配色按 z 渐变)
%   03_final/
%     uz_vz.png           u(z)/v(z) WLS 拟合曲线
%     residuals.png       拟合残差 vs z
%     budget.png          不确定度预算条形图
%   summary.mat           全部中间结果与最终 verdict
%
% 所有图均弹窗显示 (Visible='on') 并保存 PNG, 运行结束后 figure 仍在屏幕.
%
% v0.2.0, 2026-05-21.

if nargin < 1 || isempty(theta_x_mrad), theta_x_mrad = 0.20; end
if nargin < 2 || isempty(theta_y_mrad), theta_y_mrad = 0.00; end
if nargin < 3 || isempty(output_dir_base), output_dir_base = 'output'; end

this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = fileparts(pwd);
else
    proj_root = fileparts(fileparts(this_file));
end
addpath(fullfile(proj_root, 'cfg'));
addpath(genpath(fullfile(proj_root, 'src')));
addpath(fullfile(proj_root, 'viz'));

% ---- 输出子目录 ----
base_dir  = ensure_output_dir(output_dir_base, 'demo_0p2mrad');
dir_syn   = fullfile(base_dir, '01_synthetic');
dir_diag  = fullfile(base_dir, '02_fit_diagnostics');
dir_final = fullfile(base_dir, '03_final');
for d = {dir_syn, dir_diag, dir_final}
    if ~exist(d{1}, 'dir'), mkdir(d{1}); end
end

fprintf('[demo_telecentricity_0p2mrad]\n');
fprintf('  注入远心角: theta_x = %.4f mrad, theta_y = %.4f mrad\n', ...
    theta_x_mrad, theta_y_mrad);
fprintf('  输出目录  : %s\n\n', base_dir);

cfg = cfg_default();
[ok, msg] = validate_cfg(cfg);
assert(ok, sprintf('cfg invalid: %s', msg));

truth = struct();
truth.theta_x_obj_truth_mrad = theta_x_mrad;
truth.theta_y_obj_truth_mrad = theta_y_mrad;
truth.stage_apparent_x_mrad  = 0.00;
truth.stage_apparent_y_mrad  = 0.00;
test_mode_str = 'object';

all_fres = struct([]);
final_zres = struct([]);   % 保存最后一轮的 zres, 供质心轨迹图使用

% z=0 对应索引
[~, iz0] = min(abs(cfg.z_nominal_mm));

for round_id = 1:cfg.N_round
    all_zres = struct([]);

    for iz = 1:numel(cfg.z_nominal_mm)
        z = cfg.z_nominal_mm(iz);

        % 真中心位置
        dx_sensor_um = cfg.M_dimless * (truth.theta_x_obj_truth_mrad * z);
        dy_sensor_um = cfg.M_dimless * (truth.theta_y_obj_truth_mrad * z);
        [dxr_um, dyr_um] = compute_stage_runout_truth(truth, z);
        dx_sensor_um = dx_sensor_um + dxr_um;
        dy_sensor_um = dy_sensor_um + dyr_um;

        u_true = cfg.fit_window_pix/2 + dx_sensor_um / cfg.p_um_per_pix;
        v_true = cfg.fit_window_pix/2 + dy_sensor_um / cfg.p_um_per_pix;

        fprintf('z = %+.1f mm  u_true=%.4f  v_true=%.4f pix\n', z, u_true, v_true);

        frame_results = struct([]);
        for fid = 1:cfg.N_frame
            params = struct( ...
                'u_true_pix',           u_true, ...
                'v_true_pix',           v_true, ...
                'z_defocus_mm',         z, ...
                'bg_DN',                cfg.sim_default_bg_DN, ...
                'bg_tilt_u_DN_per_pix', 0, ...
                'bg_tilt_v_DN_per_pix', 0, ...
                'sigma_noise_DN',       cfg.sim_default_sigma_noise_DN, ...
                'window_size_pix',      cfg.fit_window_pix, ...
                'seed', uint32(20260521 + round_id*100000 + iz*1000 + fid));

            patch = simulate_A2_patch(params, cfg);
            fr = fit_A2_center(patch.I_DN, ...
                cfg.fit_window_pix/2, cfg.fit_window_pix/2, cfg);
            fr.zone_id_str   = 'T3';
            fr.feature_id    = 1;
            fr.round_id      = round_id;
            fr.test_mode_str = test_mode_str;

            % ---- 第 1 帧: 原始图象 + 标注图 ----
            if fid == 1
                raw_path   = fullfile(dir_syn, sprintf('z%d_raw.png', iz));
                annot_path = fullfile(dir_syn, sprintf('z%d_annot.png', iz));
                t_str = sprintf('z=%+.1f mm  sigma_PSF=%.2f pix  frame 1', ...
                    z, patch.psf_sigma_used_pix);

                save_raw_image(patch.I_DN, raw_path, true);

                plot_patch_with_centroid(patch.I_DN, fr, cfg, t_str, annot_path, true);

                % ---- z=0 第 1 帧: 边缘检测可视化 ----
                if iz == iz0 && isfield(fr, 'diagnostics') && ...
                        isfield(fr.diagnostics, 'edges')
                    ed_path = fullfile(dir_diag, 'edge_detect_z0.png');
                    ed_title = sprintf('Edge detection  z=0 mm  frame 1  (theta_x=%.2f mrad)', ...
                        theta_x_mrad);
                    plot_edge_detection(patch.I_DN, fr.diagnostics.edges, ...
                        fr, cfg, ed_title, ed_path, true);
                end

                fprintf('  [z=%+.1f frame1] u_fit=%.4f  v_fit=%.4f pix  n_rings=%d  qc=%d\n', ...
                    z, fr.u_c_pix, fr.v_c_pix, fr.n_rings_detected, fr.qc_pass);
            end

            frame_results = append_struct(frame_results, fr);
        end

        zres = per_zpoint(frame_results, cfg);
        zres.z_nominal_mm = z;
        zres.z_actual_mm  = z;
        all_zres = append_struct(all_zres, zres);

        fprintf('  per_zpoint: u=%.4f (+-%.5f)  v=%.4f (+-%.5f)  qc=%d\n', ...
            zres.u_mean_pix, zres.sigma_u_mean_wls_pix, ...
            zres.v_mean_pix, zres.sigma_v_mean_wls_pix, zres.qc_pass);
    end

    fres = per_feature_round(all_zres, test_mode_str, cfg);
    all_fres = append_struct(all_fres, fres);
    final_zres = all_zres;   % 保留最后一轮
end

summary = global_synth(all_fres, cfg);
final   = combine_object_image_verdict(summary, [], cfg);

% ---- 最终报告 ----
fprintf('\n========== 远心度反算结果 ==========\n');
fprintf('注入  theta_x = %+.4f mrad\n', theta_x_mrad);
fprintf('注入  theta_y = %+.4f mrad\n', theta_y_mrad);
if all_fres(1).qc_pass
    fprintf('反算  theta_x = %+.4f mrad\n', all_fres(1).theta_x_raw_mrad);
    fprintf('反算  theta_y = %+.4f mrad\n', all_fres(1).theta_y_raw_mrad);
    fprintf('反算  theta   = %.4f mrad\n',  all_fres(1).theta_raw_mrad);
    fprintf('误差  delta_x = %+.4f mrad\n', ...
        all_fres(1).theta_x_raw_mrad - theta_x_mrad);
else
    fprintf('per_feature_round qc_fail: %s\n', all_fres(1).qc_reason);
end
fprintf('规格  theta_spec = %.2f mrad\n', cfg.theta_spec_mrad);
fprintf('最大  theta_raw_max = %.4f mrad,  U_k2 = %.4f mrad\n', ...
    summary.theta_raw_max_mrad, summary.U_raw_k2_mrad);
fprintf('判决  %s\n', final.final_verdict_str);
fprintf('=====================================\n');

% ---- 质心轨迹图 ----
plot_centroid_trajectory(final_zres, ...
    fullfile(dir_diag, 'centroid_traj.png'), true);

% ---- 最终可视化 (uz_vz / 残差 / 不确定度) ----
if all_fres(1).qc_pass
    plot_uz_vz_fit(all_fres(1), fullfile(dir_final, 'uz_vz.png'), true);
    plot_residuals(all_fres(1), fullfile(dir_final, 'residuals.png'), true);
    if isfield(summary, 'uncertainty_budget') && ...
            isfield(summary.uncertainty_budget, 'budget_table')
        plot_uncertainty_budget(summary.uncertainty_budget, ...
            fullfile(dir_final, 'budget.png'), true);
    end
end

save(fullfile(base_dir, 'summary.mat'), ...
    'summary', 'final', 'truth', 'all_fres', 'final_zres');

fprintf('\n生成文件:\n');
fprintf('  原始图象  -> %s/z*_raw.png\n',        dir_syn);
fprintf('  标注图    -> %s/z*_annot.png\n',       dir_syn);
fprintf('  边缘检测  -> %s/edge_detect_z0.png\n', dir_diag);
fprintf('  质心轨迹  -> %s/centroid_traj.png\n',  dir_diag);
fprintf('  uz/vz拟合 -> %s/uz_vz.png\n',          dir_final);
fprintf('  残差      -> %s/residuals.png\n',       dir_final);
fprintf('  不确定度  -> %s/budget.png\n',          dir_final);
fprintf('  MAT数据   -> %s/summary.mat\n',         base_dir);
fprintf('[demo_telecentricity_0p2mrad] done\n');
end


% =========================================================
function arr = append_struct(arr, item)
    if isempty(arr)
        arr = item;
    else
        arr(end+1) = item;
    end
end
