function out = run_template_fix_review(opts)
% run_template_fix_review  A3(或指定 pattern)模板"coarse→fine 候选修复"的**全链路复核闭环**。
%
%   把"一次单 seed 的 0.182(gain≈0.85)"升级为**可复现、可归档**的判定:
%   多 seed × 多注入 θ 跑完整 run_precision_scan('theta') 链路,给出"稳定增益/bias",
%   并与 legacy 基线 + 原始(未修)模板对照做归因,按放行判据输出 PASS / FAIL。
%
%   ⚠️ MATLAB 专用:legacy fit 依赖 optimoptions,Octave 跑不了整条链路。
%
% 放行判据(三条全满足,才建议把 A3 模板从"不放行"转为"放行路径"):
%   J1 准确度@0.20: |mean(gain)-1| <= gain_tol(0.05) 且 |mean(bias)| <= bias_tol(0.01 mrad)
%   J2 稳定@0.20:   跨 seed 的 std(θ̂) <= std_tol(0.02 mrad)        ← 非"一次侥幸"
%   J3 归因:        修复(on)增益 − 原始(off)增益 >= attrib_min(0.30)  ← 确是修复在起作用
% 另给一项**诊断(非门)**:模板相对 legacy 种子的平均移动量 → 看是"真精修"还是"种子直通"。
%
% 用法:
%   out = run_template_fix_review();                         % A3, 5 seed, 全 θ 曲线
%   out = run_template_fix_review(struct('n_seed',8));
%   out = run_template_fix_review(struct('theta_list',[0 0.10 0.20]));  % 提速(3 点)
%
% 输出 out: 各配置各 seed 的 θ̂、规格点汇总(gain/bias/std)、三判据布尔、verdict_pass、
%          以及 refine_move_px(精修移动量诊断)。
%
% 运行量:默认约 (5θ×7z×10×5seed) + 2×(1θ×7z×10×5seed) + 70 ≈ 2.5k 次拟合,MATLAB 约 15–25 min。

    if nargin < 1, opts = struct(); end
    def = struct('pattern','A3', 'n_seed',5, 'theta_list',[0 0.05 0.10 0.15 0.20], ...
                 'N_frame',10, 'gain_tol',0.05, 'bias_tol_mrad',0.01, ...
                 'std_tol_mrad',0.02, 'attrib_min',0.30, 'seed_stride',1e7, 'verbose',true);
    fn = fieldnames(def);
    for i = 1:numel(fn), if ~isfield(opts, fn{i}), opts.(fn{i}) = def.(fn{i}); end, end

    pat = opts.pattern;
    thl = opts.theta_list(:)';
    iSpec = find(abs(thl - 0.20) < 1e-9, 1);  if isempty(iSpec), iSpec = numel(thl); end
    thSpec = thl(iSpec);
    base = cfg_default();
    seeds = double(base.run_seed) + (0:opts.n_seed-1) * opts.seed_stride;

    % --- 三个配置 ---
    cfg_on     = local_cfg(pat, 'template_primary', 'lm',  true);   % 候选修复:LM + 播种 legacy 质心
    cfg_off    = local_cfg(pat, 'template_primary', 'auto', false); % 原始(未修):auto(lsqnonlin)+ 整数中心
    cfg_legacy = local_cfg(pat, 'legacy',           '',    false);  % legacy 基线

    if opts.verbose
        fprintf('\n================ %s 模板候选修复 · 全链路复核 ================\n', pat);
        fprintf('n_seed=%d  N_frame=%d  规格点 θ=%.2f mrad  (MATLAB 全链路, 请耐心)\n', ...
                opts.n_seed, opts.N_frame, thSpec);
    end

    % --- Phase 1: 候选修复(on) 全曲线 × 多 seed ---
    G_on = run_grid(cfg_on, pat, thl, seeds, opts);                 % [n_seed × n_theta]
    % --- Phase 2: 规格点对照 × 多 seed ---
    G_off    = run_grid(cfg_off,    pat, thSpec, seeds, opts);      % [n_seed × 1]
    G_legacy = run_grid(cfg_legacy, pat, thSpec, seeds, opts);

    % --- 汇总 @ 规格点 ---
    hatOn = G_on(:, iSpec);
    gain_on  = mean(hatOn, 'omitnan') / thSpec;
    bias_on  = mean(hatOn, 'omitnan') - thSpec;
    std_on   = std(hatOn, 'omitnan');
    gain_off    = mean(G_off,    'omitnan') / thSpec;
    gain_legacy = mean(G_legacy, 'omitnan') / thSpec;

    % --- Phase 3(诊断): 模板相对 legacy 种子的平均移动量(真精修 vs 种子直通) ---
    refine_move_px = NaN;
    try
        refine_move_px = mean(local_template_moves(cfg_on, pat, thSpec, seeds(1)), 'omitnan');
    catch ME
        if opts.verbose, fprintf('  (精修诊断跳过: %s)\n', ME.message); end
    end

    % --- 放行判据 ---
    J1 = (abs(gain_on - 1) <= opts.gain_tol) && (abs(bias_on) <= opts.bias_tol_mrad);
    J2 = (std_on <= opts.std_tol_mrad);
    J3 = ((gain_on - gain_off) >= opts.attrib_min);
    pass = J1 && J2 && J3;

    out = struct('pattern',pat, 'theta_list',thl, 'seeds',seeds, 'n_seed',opts.n_seed, ...
        'theta_hat_on',G_on, 'theta_hat_spec_off',G_off, 'theta_hat_spec_legacy',G_legacy, ...
        'gain_on',gain_on, 'bias_on',bias_on, 'std_on',std_on, ...
        'gain_off',gain_off, 'gain_legacy',gain_legacy, 'refine_move_px',refine_move_px, ...
        'J1_accuracy',J1, 'J2_stability',J2, 'J3_attribution',J3, 'verdict_pass',pass);

    if opts.verbose, local_print(out, opts, thSpec); end
end


% ============================================================ helpers
function c = local_cfg(pat, mode, solver, seedfromlegacy)
    c = cfg_default();
    c.estimator_mode = mode;
    if ~strcmp(mode, 'legacy')
        c.template_primary_patterns = {pat};
        if ~isempty(solver), c.template_solver = solver; end
        c.template_seed_from_legacy = seedfromlegacy;
    end
end

function G = run_grid(cfg, pat, thl, seeds, opts)
% 返回 [numel(seeds) × numel(thl)] 的 θ̂_x (mrad)
    G = nan(numel(seeds), numel(thl));
    for s = 1:numel(seeds)
        o = struct('pattern',pat, 'cfg',cfg, 'theta_list',thl, 'N_frame',opts.N_frame, ...
                   'seed_base',seeds(s), 'verbose',false);
        res = run_precision_scan('theta', o);
        for j = 1:numel(thl)
            if j <= numel(res.rows) && isfinite(res.rows(j).theta_x_hat_mrad)
                G(s, j) = res.rows(j).theta_x_hat_mrad;
            end
        end
    end
end

function moves = local_template_moves(cfg, pat, theta, seed_base)
% 跑一次全链路(cfg=候选修复), 返回每帧 |模板拟合中心 − legacy 种子中心| (px)。
% ≈0 → 模板停在种子(种子直通);明显>0 → 模板真精修。
    if isfield(cfg,'sensor_center_u_pix'), uc = cfg.sensor_center_u_pix; else, uc = 2560; end
    if isfield(cfg,'sensor_center_v_pix'), vc = cfg.sensor_center_v_pix; else, vc = 2560; end
    field_uv = struct('u_sensor_pix',uc, 'v_sensor_pix',vc, 'field_id',0);
    truth = struct('theta_x_obj_truth_mrad',theta, 'theta_y_obj_truth_mrad',0, ...
                   'stage_apparent_x_mrad',0, 'stage_apparent_y_mrad',0, 'test_mode_str','object');
    ropts = struct('N_frame',10, 'seed_base',seed_base, 'viz_level','low', ...
                   'full_pipeline',false, 'return_frame_results',true, 'verbose',false);
    res = run_pattern_telecentricity(pat, field_uv, truth, cfg, ropts);
    moves = [];
    if isfield(res, 'all_frame_results')
        fr = res.all_frame_results;
        for k = 1:numel(fr)
            d = fr(k).diagnostics;
            if isfield(d,'template') && isfield(d.template,'legacy_backup') ...
                    && isfield(d.template,'u_fit_pix') && isfinite(d.template.u_fit_pix) ...
                    && isfinite(d.template.legacy_backup.u_c_pix)
                moves(end+1) = abs(d.template.u_fit_pix - d.template.legacy_backup.u_c_pix); %#ok<AGROW>
            end
        end
    end
end

function local_print(out, opts, thSpec)
    thl = out.theta_list;
    fprintf('\n[候选修复(LM+播种 legacy 质心) θ-恢复 · %d seed 均值]\n', opts.n_seed);
    fprintf('  θ_inj   mean(θ̂)   gain    bias\n');
    for j = 1:numel(thl)
        h = mean(out.theta_hat_on(:, j), 'omitnan');
        fprintf('  %5.2f   %7.4f   %.2f   %+.4f\n', thl(j), h, h / max(thl(j), eps), h - thl(j));
    end
    fprintf('\n[规格点 θ=%.2f · 三配置对照(gain,%d seed 均值)]\n', thSpec, opts.n_seed);
    fprintf('  legacy 基线          : gain = %.2f\n', out.gain_legacy);
    fprintf('  模板·原始(未修,auto) : gain = %.2f\n', out.gain_off);
    fprintf('  模板·候选修复(on)    : gain = %.2f   (bias=%+.4f, 跨seed std=%.4f)\n', ...
            out.gain_on, out.bias_on, out.std_on);
    fprintf('  [诊断] 模板相对 legacy 种子平均移动 = %.4f px  (≈0=种子直通, >0=真精修)\n', out.refine_move_px);
    fprintf('\n[放行判据]\n');
    fprintf('  J1 准确度 |gain-1|<=%.2f & |bias|<=%.3f : %s\n', opts.gain_tol, opts.bias_tol_mrad, tf(out.J1_accuracy));
    fprintf('  J2 稳定   std(θ̂@0.20)<=%.3f            : %s\n', opts.std_tol_mrad, tf(out.J2_stability));
    fprintf('  J3 归因   on-off gain差 >=%.2f          : %s\n', opts.attrib_min, tf(out.J3_attribution));
    if out.verdict_pass
        fprintf('\n  >>> 结论: PASS → 多 seed 稳定且接近真值, 建议把 %s 模板转为放行路径 <<<\n', out.pattern);
    else
        fprintf('\n  >>> 结论: FAIL → %s 仍不放行, 维持 legacy-only(查哪条判据未过)<<<\n', out.pattern);
    end
    fprintf('============================================================\n');
end

function s = tf(b), if b, s = 'PASS'; else, s = 'FAIL'; end, end
