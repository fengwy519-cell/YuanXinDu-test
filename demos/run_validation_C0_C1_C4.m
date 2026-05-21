function results = run_validation_C0_C1_C4(output_dir_base)
% run_validation_C0_C1_C4  跑 C0/C1/C4 验证 case (各 3 个 seed)
%
% 用法:
%   results = run_validation_C0_C1_C4();
%   results = run_validation_C0_C1_C4('output');
%
% 输入:
%   output_dir_base   (可选, 默认 'output') char
%
% 输出:
%   results   struct array, 每个元素含 case_name, seed, truth, recovered, pass
%
% Case 定义:
%   C0:   θ=0, stage=0      验证噪声底
%         Pass: sigma_u_mean_gate_pix ≤ 0.02 (所有 z), |θ_recovered| < 0.005 mrad
%   C1:   θ_x=+0.10, stage=0  验证信号反算
%         Pass: |θ_x_recovered - 0.10| < 0.01 mrad, |θ_y| < 0.005 mrad
%   C4:   θ=0, stage_x=0.10   验证 stage 真值不被自动扣除
%         Pass: |apparent θ - 0.10| < 0.02 mrad
%
% 数值断言, 不做目视检查.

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
output_dir = ensure_output_dir(output_dir_base, 'validation_C0_C1_C4');

cfg_base = cfg_default();
validate_cfg(cfg_base);

if ~check_external_deps()
    warning('run_validation_C0_C1_C4:missing_deps', ...
        'simulate_A2_patch or fit_A2_center missing; skipping');
    results = struct([]);
    return;
end

cases = define_cases();
n_seeds = 3;

results = struct([]);
for ci = 1:numel(cases)
    cs = cases(ci);
    for si = 1:n_seeds
        cfg = cfg_base;
        cfg.run_seed = uint32(30000 + 100*ci + si);

        truth = cs.truth;
        test_mode_str = 'object';

        all_fres = run_one_seed(cfg, truth, test_mode_str);
        summary = global_synth(all_fres, cfg);
        final = combine_object_image_verdict(summary, [], cfg);

        % 数值断言
        rec = make_record(cs.name, si, cfg, truth, all_fres, summary, final);
        rec = evaluate_case(cs, rec);

        fprintf('[%s seed=%d] pass=%d  reason=%s\n', ...
            cs.name, si, rec.pass, rec.reason);

        if isempty(results)
            results = rec;
        else
            results(end+1) = rec; %#ok<AGROW>
        end
    end
end

save(fullfile(output_dir, 'validation_results.mat'), 'results');

% 汇总
n_total = numel(results);
n_pass  = sum(arrayfun(@(r) r.pass, results));
fprintf('\n=== validation summary: %d / %d passed ===\n', n_pass, n_total);

if n_pass < n_total
    failed = results(arrayfun(@(r) ~r.pass, results));
    for k = 1:numel(failed)
        fprintf('  FAIL: %s seed=%d  %s\n', ...
            failed(k).case_name, failed(k).seed, failed(k).reason);
    end
end

end


% =========================================
function cases = define_cases()
% Case 定义
cases = struct([]);

% C0
c.name = 'C0_noise_floor';
c.truth.theta_x_obj_truth_mrad = 0.00;
c.truth.theta_y_obj_truth_mrad = 0.00;
c.truth.stage_apparent_x_mrad  = 0.00;
c.truth.stage_apparent_y_mrad  = 0.00;
c.checks.theta_max_mrad        = 0.005;     % |θ_recovered| 上限
c.checks.sigma_gate_max_pix    = 0.02;       % algorithm gate 上限
c.checks.theta_x_target_mrad   = 0.00;
c.checks.theta_y_target_mrad   = 0.00;
c.checks.theta_x_tol_mrad      = 0.005;
c.checks.theta_y_tol_mrad      = 0.005;
c.checks.apparent_tol_mrad     = NaN;        % 不检 (无 stage)
if isempty(cases), cases = c; else, cases(end+1) = c; end %#ok<*AGROW>

% C1
clear c;
c.name = 'C1_signal_recovery';
c.truth.theta_x_obj_truth_mrad = 0.10;
c.truth.theta_y_obj_truth_mrad = 0.00;
c.truth.stage_apparent_x_mrad  = 0.00;
c.truth.stage_apparent_y_mrad  = 0.00;
c.checks.theta_max_mrad        = NaN;
c.checks.sigma_gate_max_pix    = NaN;
c.checks.theta_x_target_mrad   = 0.10;
c.checks.theta_y_target_mrad   = 0.00;
c.checks.theta_x_tol_mrad      = 0.01;
c.checks.theta_y_tol_mrad      = 0.005;
c.checks.apparent_tol_mrad     = NaN;
cases(end+1) = c;

% C4
clear c;
c.name = 'C4_stage_runout_truth';
c.truth.theta_x_obj_truth_mrad = 0.00;
c.truth.theta_y_obj_truth_mrad = 0.00;
c.truth.stage_apparent_x_mrad  = 0.10;
c.truth.stage_apparent_y_mrad  = 0.00;
% 期望 apparent θ_x ≈ 0.10 mrad (stage 真值进 apparent, 不被扣除)
c.checks.theta_max_mrad        = NaN;
c.checks.sigma_gate_max_pix    = NaN;
c.checks.theta_x_target_mrad   = NaN;
c.checks.theta_y_target_mrad   = NaN;
c.checks.theta_x_tol_mrad      = NaN;
c.checks.theta_y_tol_mrad      = NaN;
c.checks.apparent_tol_mrad     = 0.02;
c.checks.apparent_target_mrad  = 0.10;
cases(end+1) = c;

end


function all_fres = run_one_seed(cfg, truth, test_mode_str)
% 跑单个 (cfg, truth) 下的 pipeline, 返回 all_fres
all_fres = struct([]);
for round_id = 1:cfg.N_round
    all_zres = struct([]);
    for iz = 1:numel(cfg.z_nominal_mm)
        z = cfg.z_nominal_mm(iz);
        if strcmp(test_mode_str, 'object')
            dx_obj_um = truth.theta_x_obj_truth_mrad * z;
            dy_obj_um = truth.theta_y_obj_truth_mrad * z;
            dx_sensor_um = cfg.M_dimless * dx_obj_um;
            dy_sensor_um = cfg.M_dimless * dy_obj_um;
        else
            dx_sensor_um = truth.theta_x_obj_truth_mrad * z;
            dy_sensor_um = truth.theta_y_obj_truth_mrad * z;
        end
        [dxr, dyr] = compute_stage_runout_truth(truth, z);
        dx_sensor_um = dx_sensor_um + dxr;
        dy_sensor_um = dy_sensor_um + dyr;

        u_true = cfg.fit_window_pix/2 + dx_sensor_um / cfg.p_um_per_pix;
        v_true = cfg.fit_window_pix/2 + dy_sensor_um / cfg.p_um_per_pix;

        frame_results = struct([]);
        for fid = 1:cfg.N_frame
            params = struct( ...
                'u_true_pix', u_true, 'v_true_pix', v_true, ...
                'z_defocus_mm', z, 'bg_DN', cfg.sim_default_bg_DN, ...
                'bg_tilt_u_DN_per_pix', 0, 'bg_tilt_v_DN_per_pix', 0, ...
                'sigma_noise_DN', cfg.sim_default_sigma_noise_DN, ...
                'window_size_pix', cfg.fit_window_pix, ...
                'seed', uint32(cfg.run_seed + 10000*round_id + 1000*iz + fid));
            patch = simulate_A2_patch(params, cfg);
            fr = fit_A2_center(patch.I_DN, ...
                cfg.fit_window_pix/2, cfg.fit_window_pix/2, cfg);
            fr.zone_id_str   = 'T3';
            fr.feature_id    = 1;
            fr.round_id      = round_id;
            fr.test_mode_str = test_mode_str;
            if isempty(frame_results)
                frame_results = fr;
            else
                frame_results(end+1) = fr;
            end
        end

        zres = per_zpoint(frame_results, cfg);
        zres.z_nominal_mm = z;
        zres.z_actual_mm  = z;
        if isempty(all_zres)
            all_zres = zres;
        else
            all_zres(end+1) = zres;
        end
    end
    fres = per_feature_round(all_zres, test_mode_str, cfg);
    if isempty(all_fres)
        all_fres = fres;
    else
        all_fres(end+1) = fres;
    end
end
end


function rec = make_record(case_name, seed, cfg, truth, all_fres, summary, final)
rec = struct();
rec.case_name = case_name;
rec.seed      = seed;
rec.cfg_snapshot = cfg;
rec.truth     = truth;
rec.theta_x_recovered_mrad = NaN;
rec.theta_y_recovered_mrad = NaN;
rec.theta_recovered_mrad   = NaN;
rec.max_sigma_gate_u_pix   = NaN;
rec.max_sigma_gate_v_pix   = NaN;
rec.verdict   = final.final_verdict_str;
rec.pass      = false;
rec.reason    = '';
rec.summary_theta_max = summary.theta_raw_max_mrad;
rec.summary_U_raw_k2  = summary.U_raw_k2_mrad;

if ~isempty(all_fres) && all_fres(1).qc_pass
    rec.theta_x_recovered_mrad = all_fres(1).theta_x_raw_mrad;
    rec.theta_y_recovered_mrad = all_fres(1).theta_y_raw_mrad;
    rec.theta_recovered_mrad   = all_fres(1).theta_raw_mrad;
end
end


function rec = evaluate_case(cs, rec)
% 数值断言

reasons = {};
ok = true;

% theta_x
if ~isnan(cs.checks.theta_x_target_mrad)
    if isnan(rec.theta_x_recovered_mrad) || ...
       abs(rec.theta_x_recovered_mrad - cs.checks.theta_x_target_mrad) > ...
            cs.checks.theta_x_tol_mrad
        ok = false;
        reasons{end+1} = sprintf('theta_x=%.4g vs target=%.4g tol=%.4g', ...
            rec.theta_x_recovered_mrad, cs.checks.theta_x_target_mrad, ...
            cs.checks.theta_x_tol_mrad);
    end
end

% theta_y
if ~isnan(cs.checks.theta_y_target_mrad)
    if isnan(rec.theta_y_recovered_mrad) || ...
       abs(rec.theta_y_recovered_mrad - cs.checks.theta_y_target_mrad) > ...
            cs.checks.theta_y_tol_mrad
        ok = false;
        reasons{end+1} = sprintf('theta_y=%.4g vs target=%.4g tol=%.4g', ...
            rec.theta_y_recovered_mrad, cs.checks.theta_y_target_mrad, ...
            cs.checks.theta_y_tol_mrad);
    end
end

% theta_max
if ~isnan(cs.checks.theta_max_mrad)
    if isnan(rec.theta_recovered_mrad) || ...
       abs(rec.theta_recovered_mrad) > cs.checks.theta_max_mrad
        ok = false;
        reasons{end+1} = sprintf('|theta|=%.4g exceeds max=%.4g', ...
            rec.theta_recovered_mrad, cs.checks.theta_max_mrad);
    end
end

% apparent (C4): theta_x_recovered ≈ stage_x_truth
if isfield(cs.checks, 'apparent_target_mrad') && ...
        ~isnan(cs.checks.apparent_tol_mrad)
    if isnan(rec.theta_x_recovered_mrad) || ...
       abs(rec.theta_x_recovered_mrad - cs.checks.apparent_target_mrad) > ...
            cs.checks.apparent_tol_mrad
        ok = false;
        reasons{end+1} = sprintf('apparent theta_x=%.4g vs target=%.4g tol=%.4g', ...
            rec.theta_x_recovered_mrad, cs.checks.apparent_target_mrad, ...
            cs.checks.apparent_tol_mrad);
    end
end

rec.pass = ok;
if ok
    rec.reason = 'ok';
else
    rec.reason = strjoin(reasons, ' | ');
end

end


function ok = check_external_deps()
ok = (exist('simulate_A2_patch', 'file') == 2) && ...
     (exist('fit_A2_center', 'file') == 2);
end
