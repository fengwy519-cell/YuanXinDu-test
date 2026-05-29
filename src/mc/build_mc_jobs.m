function jobs = build_mc_jobs(mc_cfg)
% build_mc_jobs  (Task 5A; 5E Step A 连续 phase; 5E 多帧 MC) 展开 MC 矩阵为扁平 job 列表
%
% 用法:
%   jobs = build_mc_jobs(mc_cfg);   % mc_cfg 来自 get_mc_preset
%
% 输入 mc_cfg (字段见 get_mc_preset):
%   .patterns           cell
%   .z_mm               vector
%   .sigma_noise_DN     vector
%   .n_seeds            uint32   每 (pattern,noise) 的 **ray(measurement/phase) 数**
%   .n_frames           uint32   (可选, 默认 1) 每 (ray, z) 的 **帧数** (同相位重复曝光)
%   .seed_base          uint32
%   .phase_mode         (可选) 'continuous' (默认) | 'fixed'
%   .fixed_phase_pix    (可选) phase_mode='fixed' 时所有 ray 用的常量 phase (默认 0.5)
%
% 输出 jobs  struct array [N_jobs × 1], 每元素:
%   .job_idx            uint32, 1..N_jobs (扁平 idx)
%   .pattern            char
%   .z_mm               double
%   .sigma_noise_DN     double
%   .phase_u_pix        double, 亚像素相位 ∈ [0,1) (per-ray, u/v 独立; 同 ray 跨 z/frame 共享)
%   .phase_v_pix        double
%   .ray_idx            uint32, **ray(measurement/phase) 全局编号** (zero-slope 按它分组)
%   .z_idx              uint32, ray 内 z 序号 (1..n_z)
%   .frame_idx          uint32, (ray,z) 内帧序号 (1..n_frames)
%   .seed               uint32, 该 (ray,z,frame) 的 noise 种子 (= seed_base + job_idx, 确定性)
%
% === Task 5E 结构 (Path B) ===
% 1) **连续 phase** (Step A): 每 ray 用 seed 派生一组连续 phase ∈ [0,1) (u/v 独立),
%    取代离散 {0.25,0.5,0.75} 三相位 (人为三峰).
% 2) **ray = 一次焦面扫描 (一个 phase, 跨所有 z)**; z 在 ray 内层. 同 ray 跨 z 共享 phase.
% 3) **多帧 (本次)**: 每 (ray, z) 再展 n_frames 帧 (同相位、独立 noise), 对应真实测量
%    每 z 拍 N_frame 帧. zero-slope 验收先把同 (ray,z) 的帧平均成 per-z 质心, 再拟斜率
%    → 直接得交付物 θ_fake (随机噪声随帧平均缩, 跨相位 systematic 不缩), 无需 σ 代理.
%    n_frames=1 时退化为单帧 (旧行为).
%
% 展开顺序 (从慢到快): pattern → noise → ray(phase) → z → frame
%   ⇒ coverage 仍按 (pattern,z) 切片 (与排布无关); zero-slope 按 ray_idx 分组、(ray,z)
%     帧平均.
%
% 设计:
%   - 每个 job 自包含 (parfor-safe); seed 一一对应 (seed_base 固定 → 完全可复现);
%   - phase u/v 独立 (检测 u/v 非对称问题).

required = {'patterns','z_mm','sigma_noise_DN','n_seeds','seed_base'};
for k = 1:numel(required)
    assert(isfield(mc_cfg, required{k}), ...
        'build_mc_jobs:missing_field', 'mc_cfg.%s 缺失', required{k});
end

% phase 选项 (Step A)
if ~isfield(mc_cfg, 'phase_mode') || isempty(mc_cfg.phase_mode)
    mc_cfg.phase_mode = 'continuous';
end
if ~isfield(mc_cfg, 'fixed_phase_pix') || isempty(mc_cfg.fixed_phase_pix)
    mc_cfg.fixed_phase_pix = 0.5;
end
% 帧数 (默认 1 = 单帧, 向后兼容)
if ~isfield(mc_cfg, 'n_frames') || isempty(mc_cfg.n_frames)
    mc_cfg.n_frames = 1;
end

patterns  = mc_cfg.patterns;
z_arr     = mc_cfg.z_mm(:);
sigma_arr = mc_cfg.sigma_noise_DN(:);
n_seeds   = double(mc_cfg.n_seeds);
n_frames  = double(mc_cfg.n_frames);
seed_base = uint32(mc_cfg.seed_base);

n_pat   = numel(patterns);
n_z     = numel(z_arr);
n_noise = numel(sigma_arr);
n_rays_total = n_pat * n_noise * n_seeds;       % 每 (pattern,noise) n_seeds 条 ray
N_total      = n_rays_total * n_z * n_frames;   % z 内层, frame 最内层

assert(n_frames >= 1, 'build_mc_jobs:bad_n_frames', 'n_frames 须 ≥ 1');
assert(N_total > 0 && N_total < 2e7, ...
    'build_mc_jobs:bad_total', 'N_jobs=%d unreasonable', N_total);

% --- 连续 phase: [n_rays_total × 2], 每条 ray 一组 (phase_u, phase_v) ---
P = local_make_phases(n_rays_total, mc_cfg, seed_base);

jobs = repmat(make_empty_job(), N_total, 1);
k   = 0;
ray = 0;
for ip = 1:n_pat
    for in = 1:n_noise
        for is = 1:n_seeds
            ray = ray + 1;
            ph_u = P(ray, 1);
            ph_v = P(ray, 2);
            for iz = 1:n_z
                for iff = 1:n_frames
                    k = k + 1;
                    jobs(k).job_idx        = uint32(k);
                    jobs(k).pattern        = char(patterns{ip});
                    jobs(k).z_mm           = double(z_arr(iz));
                    jobs(k).sigma_noise_DN = double(sigma_arr(in));
                    jobs(k).phase_u_pix    = ph_u;
                    jobs(k).phase_v_pix    = ph_v;
                    jobs(k).ray_idx        = uint32(ray);
                    jobs(k).z_idx          = uint32(iz);
                    jobs(k).frame_idx      = uint32(iff);
                    jobs(k).seed           = uint32(seed_base + uint32(k));
                end
            end
        end
    end
end

assert(k == N_total, 'build_mc_jobs:count_mismatch');

end


% =========================================================================
function P = local_make_phases(n_rays, mc_cfg, seed_base)
% 返回 [n_rays × 2] phase ∈ [0,1). 'fixed' → 常量; 'continuous' → seed 派生.
% continuous 用 save/restore 包住全局 rng, 对调用方无副作用; 同 seed_base 可复现.
if strcmpi(mc_cfg.phase_mode, 'fixed')
    P = repmat(double(mc_cfg.fixed_phase_pix), n_rays, 2);
    return;
end
try
    s = rng;
    rng(double(seed_base), 'twister');
    P = rand(n_rays, 2);
    rng(s);
catch
    s = rand('state');
    rand('twister', double(seed_base));
    P = rand(n_rays, 2);
    rand('state', s);
end
end


function job = make_empty_job()
job = struct( ...
    'job_idx',        uint32(0), ...
    'pattern',        '', ...
    'z_mm',           0, ...
    'sigma_noise_DN', 0, ...
    'phase_u_pix',    0, ...
    'phase_v_pix',    0, ...
    'ray_idx',        uint32(0), ...
    'z_idx',          uint32(0), ...
    'frame_idx',      uint32(0), ...
    'seed',           uint32(0));
end
