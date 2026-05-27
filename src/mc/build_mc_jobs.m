function jobs = build_mc_jobs(mc_cfg)
% build_mc_jobs  (Task 5A) 把 MC 矩阵展开为扁平 job 列表 (一个 job = 一次拟合)
%
% 用法:
%   jobs = build_mc_jobs(mc_cfg);   % mc_cfg 来自 get_mc_preset
%
% 输入 mc_cfg (字段见 get_mc_preset):
%   .patterns           cell
%   .z_mm               vector
%   .sigma_noise_DN     vector
%   .phases_pix         vector
%   .n_seeds            uint32
%   .seed_base          uint32
%
% 输出 jobs  struct array [N_jobs × 1], 每元素:
%   .job_idx            uint32, 1..N_jobs (扁平 idx)
%   .pattern            char,  例 'A3'
%   .z_mm               double
%   .sigma_noise_DN     double
%   .phase_u_pix        double, 亚像素相位 (取自 phases_pix)
%   .phase_v_pix        double, 同 phase_u (本版用同值, 留出独立扩展空间)
%   .seed               uint32, seed_base + job_idx - 1 (确定性)
%
% 展开顺序 (从慢到快):
%   pattern → z → noise → phase → seed
% 把 seed 作为内层循环, 便于按 (pattern,z,noise,phase) cell 一次性切片做
% coverage 统计 (Task 5B).
%
% 设计:
%   - 每个 job 自包含 (parfor-safe), 不依赖共享状态;
%   - phase_u = phase_v 让 (u, v) 同步偏移, 检测 u/v 对称性出问题时立刻可见;
%   - seed 一一对应, 同 job_idx 必然重现同一拟合 (mc_cfg.seed_base 固定时).

required = {'patterns','z_mm','sigma_noise_DN','phases_pix','n_seeds','seed_base'};
for k = 1:numel(required)
    assert(isfield(mc_cfg, required{k}), ...
        'build_mc_jobs:missing_field', 'mc_cfg.%s 缺失', required{k});
end

patterns       = mc_cfg.patterns;
z_arr          = mc_cfg.z_mm(:);
sigma_arr      = mc_cfg.sigma_noise_DN(:);
phase_arr      = mc_cfg.phases_pix(:);
n_seeds        = double(mc_cfg.n_seeds);
seed_base      = uint32(mc_cfg.seed_base);

n_pat   = numel(patterns);
n_z     = numel(z_arr);
n_noise = numel(sigma_arr);
n_phase = numel(phase_arr);
N_total = n_pat * n_z * n_noise * n_phase * n_seeds;

assert(N_total > 0 && N_total < 2e7, ...
    'build_mc_jobs:bad_total', 'N_jobs=%d unreasonable', N_total);

jobs = repmat(make_empty_job(), N_total, 1);
k = 0;
for ip = 1:n_pat
    for iz = 1:n_z
        for in = 1:n_noise
            for ih = 1:n_phase
                for is = 1:n_seeds
                    k = k + 1;
                    jobs(k).job_idx        = uint32(k);
                    jobs(k).pattern        = char(patterns{ip});
                    jobs(k).z_mm           = double(z_arr(iz));
                    jobs(k).sigma_noise_DN = double(sigma_arr(in));
                    jobs(k).phase_u_pix    = double(phase_arr(ih));
                    jobs(k).phase_v_pix    = double(phase_arr(ih));
                    jobs(k).seed           = uint32(seed_base + uint32(k - 1));
                end
            end
        end
    end
end

assert(k == N_total, 'build_mc_jobs:count_mismatch');

end


function job = make_empty_job()
job = struct( ...
    'job_idx',        uint32(0), ...
    'pattern',        '', ...
    'z_mm',           0, ...
    'sigma_noise_DN', 0, ...
    'phase_u_pix',    0, ...
    'phase_v_pix',    0, ...
    'seed',           uint32(0));
end
