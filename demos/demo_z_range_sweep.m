function T = demo_z_range_sweep(output_dir_base)
% demo_z_range_sweep  z 范围扫描 (v0.1 数据表骨架, 完整运行可推到 v0.2)
%
% 用法:
%   T = demo_z_range_sweep();
%   T = demo_z_range_sweep('output');
%
% 输出:
%   T   table, z_range_sweep_data 数据表
%
% v0.1 行为:
%   - 数据表字段和输出路径必须固定
%   - records 可全为 NaN (本周占位)
%   - v0.2 在 TODO 处实现完整 end-to-end 收集
%
% 数据表字段:
%   z_range_label, z_range_span_mm, n_z_points, seed,
%   qc_pass_rate_pct, mean_center_err_pix, rms_resid_u_pix,
%   theta_x_bias_mrad, theta_x_scatter_mrad, U_raw_k2_mrad

this_file = mfilename('fullpath');
if isempty(this_file)
    proj_root = pwd;
else
    proj_root = fileparts(fileparts(this_file));
end
addpath(genpath(fullfile(proj_root, 'solve'))); addpath(genpath(fullfile(proj_root, 'simulate'))); addpath(genpath(fullfile(proj_root, 'reliability')));

if nargin < 1
    output_dir_base = 'output';
end
output_dir = ensure_output_dir(output_dir_base, 'z_range_sweep');

cfg = cfg_default();
validate_cfg(cfg);

% z 扫描 ranges
z_ranges_mm = {
    [-0.5, 0, 0.5], ...
    [-1.0, -0.5, 0, 0.5, 1.0], ...
    [-1.5, -1.0, -0.5, 0, 0.5, 1.0, 1.5], ...
    [-2.0, -1.0, 0, 1.0, 2.0]
};
truth_theta_x_obj_mrad = 0.10; %#ok<NASGU>  % v0.2 用
n_seeds = 5;

record_fields = {'z_range_label', 'z_range_span_mm', 'n_z_points', ...
                 'seed', 'qc_pass_rate_pct', 'mean_center_err_pix', ...
                 'rms_resid_u_pix', 'theta_x_bias_mrad', ...
                 'theta_x_scatter_mrad', 'U_raw_k2_mrad'};

% 用 cell array 累积
n_total = numel(z_ranges_mm) * n_seeds;
records = cell(n_total, numel(record_fields));

row = 0;
for rk = 1:numel(z_ranges_mm)
    z_list = z_ranges_mm{rk};
    for s = 1:n_seeds
        row = row + 1;
        cfg_local = cfg;
        cfg_local.z_nominal_mm = z_list;
        cfg_local.run_seed = uint32(20000 + 100*rk + s);

        % TODO v0.2: 跑完整 end-to-end 收集指标
        % v0.1 占位 (NaN), 数据表结构必须正确以便 v0.2 直接填值
        records(row, :) = { ...
            sprintf('R%d', rk), ...                          % z_range_label
            max(z_list) - min(z_list), ...                   % z_range_span_mm
            numel(z_list), ...                               % n_z_points
            s, ...                                           % seed
            NaN, ...                                         % qc_pass_rate_pct
            NaN, ...                                         % mean_center_err_pix
            NaN, ...                                         % rms_resid_u_pix
            NaN, ...                                         % theta_x_bias_mrad
            NaN, ...                                         % theta_x_scatter_mrad
            NaN ...                                          % U_raw_k2_mrad
        };
    end
end

T = cell2table(records, 'VariableNames', record_fields);

csv_path = fullfile(output_dir, 'z_range_sweep_data.csv');
writetable(T, csv_path);

mat_path = fullfile(output_dir, 'z_range_sweep_data.mat');
save(mat_path, 'T', 'z_ranges_mm', 'n_seeds');

fprintf('z_range_sweep: data table skeleton created (v0.1, records=NaN).\n');
fprintf('CSV: %s\n', csv_path);
fprintf('MAT: %s\n', mat_path);

end
