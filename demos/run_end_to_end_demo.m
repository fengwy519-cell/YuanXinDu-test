function final = run_end_to_end_demo(output_dir_base)
% run_end_to_end_demo  端到端 demo: 注入 θ_x=0.10 mrad, 跑完 pipeline, 验证反算
%
% 用法:
%   run_end_to_end_demo();
%   run_end_to_end_demo('output');
%
% 输入:
%   output_dir_base   (可选, 默认 'output') char
%
% 输出:
%   final             最终 verdict struct (来自 combine_object_image_verdict)
%
% 流程:
%   1. cfg + validate
%   2. truth 设定: θ_x_obj=+0.10 mrad, θ_y=0, stage_apparent=0
%   3. 多 round × 多 z × 多 frame:
%        - 计算每帧真中心 (含 stage 真值叠加)
%        - simulate_A2_patch → patch
%        - fit_A2_center → fr; 补 zone/feature/round/test_mode 字段
%   4. per_zpoint, per_feature_round, global_synth
%   5. combine_object_image_verdict (image=[])
%   6. 输出 figures, MAT
%
% 依赖: simulate_A2_patch (仿真侧), fit_A2_center (拟合侧).
%   若不可用, 整个 demo 跳过并打印警告.

this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = pwd;
else
    proj_root = fileparts(fileparts(this_file));
end
addpath(fullfile(proj_root, 'cfg'));
addpath(genpath(fullfile(proj_root, 'src')));
addpath(fullfile(proj_root, 'viz'));

if nargin < 1
    output_dir_base = 'output';
end
output_dir = ensure_output_dir(output_dir_base, 'e2e_demo');

cfg = cfg_default();
[ok, msg] = validate_cfg(cfg);
assert(ok, sprintf('cfg invalid: %s', msg));

% 检查依赖
if ~check_external_deps()
    warning('run_end_to_end_demo:missing_deps', ...
        ['simulate_A2_patch or fit_A2_center not on path; ', ...
         'demo cannot run without simulator + fitter. ', ...
         'Returning empty final struct.']);
    final = struct('final_verdict_str', 'NO_VALID_FEATURE');
    return;
end

% --- truth ---
truth = struct();
truth.theta_x_obj_truth_mrad = 0.10;
truth.theta_y_obj_truth_mrad = 0.00;
truth.stage_apparent_x_mrad  = 0.00;
truth.stage_apparent_y_mrad  = 0.00;
test_mode_str = 'object';

all_fres = struct([]);

for round_id = 1:cfg.N_round
    all_zres = struct([]);

    for iz = 1:numel(cfg.z_nominal_mm)
        z = cfg.z_nominal_mm(iz);

        % 真中心 (sensor 坐标系, 1-based, 局部窗内)
        % truth θ_obj → object plane 横向位移 (μm) = θ * z
        % image-side sensor 位移 = M * object 位移 (因 |M|=1)
        if strcmp(test_mode_str, 'object')
            dx_obj_um = truth.theta_x_obj_truth_mrad * z;
            dy_obj_um = truth.theta_y_obj_truth_mrad * z;
            dx_sensor_um = cfg.M_dimless * dx_obj_um;
            dy_sensor_um = cfg.M_dimless * dy_obj_um;
        else
            dx_sensor_um = truth.theta_x_obj_truth_mrad * z;
            dy_sensor_um = truth.theta_y_obj_truth_mrad * z;
        end

        % 叠加 stage runout 真值 (与 cfg.u_stage_residual 彻底分开)
        [dxr_um, dyr_um] = compute_stage_runout_truth(truth, z);
        dx_sensor_um = dx_sensor_um + dxr_um;
        dy_sensor_um = dy_sensor_um + dyr_um;

        u_true = cfg.fit_window_pix/2 + dx_sensor_um / cfg.p_um_per_pix;
        v_true = cfg.fit_window_pix/2 + dy_sensor_um / cfg.p_um_per_pix;

        % 多帧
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
                'seed', uint32(cfg.run_seed + 10000*round_id + 1000*iz + fid));

            patch = simulate_A2_patch(params, cfg); %#ok<NASGU>
            fr = fit_A2_center(patch.I_DN, ...
                cfg.fit_window_pix/2, cfg.fit_window_pix/2, cfg);

            % 补分组字段
            fr.zone_id_str   = 'T3';
            fr.feature_id    = 1;
            fr.round_id      = round_id;
            fr.test_mode_str = test_mode_str;

            frame_results = append_struct(frame_results, fr);
        end

        zres = per_zpoint(frame_results, cfg);
        zres.z_nominal_mm = z;
        zres.z_actual_mm  = z;
        all_zres = append_struct(all_zres, zres);
    end

    fres = per_feature_round(all_zres, test_mode_str, cfg);
    all_fres = append_struct(all_fres, fres);
end

summary = global_synth(all_fres, cfg);
final = combine_object_image_verdict(summary, [], cfg);

% --- 报告 ---
fprintf('========== run_end_to_end_demo ==========\n');
fprintf('Truth   theta_x = %.4f mrad, theta_y = %.4f mrad\n', ...
    truth.theta_x_obj_truth_mrad, truth.theta_y_obj_truth_mrad);
if all_fres(1).qc_pass
    fprintf('Recover theta_x = %.4f mrad, theta_y = %.4f mrad\n', ...
        all_fres(1).theta_x_raw_mrad, all_fres(1).theta_y_raw_mrad);
else
    fprintf('per_feature_round qc_fail: %s\n', all_fres(1).qc_reason);
end
fprintf('theta_raw_max = %.4f mrad, U_raw_k2 = %.4f mrad\n', ...
    summary.theta_raw_max_mrad, summary.U_raw_k2_mrad);
fprintf('Final verdict: %s\n', final.final_verdict_str);

% --- 出图 ---
if all_fres(1).qc_pass
    plot_uz_vz_fit(all_fres(1), fullfile(output_dir, 'uz_vz.png'));
    plot_residuals(all_fres(1), fullfile(output_dir, 'residuals.png'));
    if isfield(summary, 'uncertainty_budget') && ...
            isfield(summary.uncertainty_budget, 'budget_table')
        plot_uncertainty_budget(summary.uncertainty_budget, ...
            fullfile(output_dir, 'budget.png'));
    end
end

save(fullfile(output_dir, 'summary.mat'), 'summary', 'final', 'truth', 'all_fres');
fprintf('All artifacts in %s\n', output_dir);

end


% =========================================
function ok = check_external_deps()
% 检查 simulate_A2_patch 和 fit_A2_center 是否在 path
ok = (exist('simulate_A2_patch', 'file') == 2) && ...
     (exist('fit_A2_center', 'file') == 2);
end


function arr = append_struct(arr, item)
% 给 struct array 追加一项, 兼容空数组
if isempty(arr)
    arr = item;
else
    arr(end+1) = item;
end
end
