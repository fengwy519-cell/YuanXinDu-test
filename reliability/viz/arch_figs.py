#!/usr/bin/env python3
# arch_figs.py — 远心度工具集 架构/工作流 PNG 图 (中文标注, 与 report_figs 同字体栈)
#   python3 reliability/viz/arch_figs.py  →  output/report_figs/  (并由调用方拷入 results/figs/)
# 三张:  arch_layers (三层架构) · arch_workflow (端到端工作流) · arch_algo (算法框架原理)
import os
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

for fp in ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc',
           '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc']:
    if os.path.exists(fp):
        font_manager.fontManager.addfont(fp)
        plt.rcParams['font.family'] = font_manager.FontProperties(fname=fp).get_name()
        break
plt.rcParams.update({'axes.unicode_minus': False, 'savefig.bbox': 'tight', 'savefig.dpi': 170})
D = 'output/report_figs'; os.makedirs(D, exist_ok=True)

GRN, BLU, RED = '#e8f4e8', '#eef2fb', '#fbeeee'
GRN_E, BLU_E, RED_E = '#55a868', '#4c72b0', '#c44e52'
YEL, GRY = '#fff3cd', '#666666'

def box(ax, x, y, w, h, text, fc='white', ec='black', fs=9.5, lw=1.1, bold=False):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0.015,rounding_size=0.06',
                                facecolor=fc, edgecolor=ec, linewidth=lw))
    ax.text(x + w/2, y + h/2, text, ha='center', va='center', fontsize=fs,
            fontweight='bold' if bold else 'normal', color='black', linespacing=1.35)

def arrow(ax, p1, p2, color='black', lw=1.8, style='-|>', ms=12):
    ax.add_patch(FancyArrowPatch(p1, p2, arrowstyle=style, mutation_scale=ms,
                                 color=color, lw=lw, shrinkA=2, shrinkB=2))

# ============================================================ 1. 三层架构
def fig_layers():
    fig, ax = plt.subplots(figsize=(12.2, 8.2)); ax.set_xlim(0, 12.2); ax.set_ylim(0, 8.2); ax.axis('off')
    ax.text(6.1, 7.95, '远心度测量工具集 — 三层架构', ha='center', fontsize=16, fontweight='bold')
    ax.text(6.1, 7.55, 'solve(可独立打包,不向外依赖) ← simulate ← reliability;粗箭头 = 依赖方向', ha='center', fontsize=10.5, color=GRY)

    # band: (y0, h, fc, ec, name, [submodules])
    bands = [
        (5.55, 1.55, RED, RED_E, 'reliability/\n可信度\n(依赖 solve+simulate)',
         [('mc/', 'nominal MC\nvalidate_nominal_deliverable\nσ_model 探针'),
          ('probes/', 'pixel_locking · aa\nphase · bootstrap'),
          ('表征/成套', 'run_precision_scan\ncompare · repeat\nrun_*_suite')]),
        (3.35, 1.55, BLU, BLU_E, 'simulate/\n仿真\n(依赖 solve)',
         [('core/', 'simulate_feature_patch\nrender+PSF+噪声+量化'),
          ('drivers/', 'run_pattern_\ntelecentricity'),
          ('glue/', 'truth/alias 注入\ntemplate-shadow 切换'),
          ('report/ viz/', 'octave_compat/')]),
        (0.75, 2.05, GRN, GRN_E, 'solve/\n★ 解算核心\n(不向外依赖\n可独立打包)',
         [('config/ geometry/', 'cfg_default · build_feature_spec\ncompute_psf_sigma'),
          ('single_frame/', 'legacy 边缘法\n+ PSF 模板法\n(varpro+QR+LM)'),
          ('per_z/ telecentricity/', 'per_zpoint → per_feature_round(WLS)\n→ U 合成 → 护带判定')]),
    ]
    for y0, h, fc, ec, name, subs in bands:
        ax.add_patch(FancyBboxPatch((0.3, y0), 11.6, h, boxstyle='round,pad=0.02,rounding_size=0.08',
                                    facecolor=fc, edgecolor=ec, linewidth=2.2))
        ax.text(1.55, y0 + h/2, name, ha='center', va='center', fontsize=11, fontweight='bold', color=ec, linespacing=1.4)
        x = 2.95; avail = 11.7 - x; n = len(subs); gap = 0.18; bw = (avail - gap*(n-1)) / n; bh = h - 0.45
        for nm, body in subs:
            box(ax, x, y0 + 0.22, bw, bh, ('%s\n%s' % (nm, body)), fc='white', ec=ec, fs=9.2)
            ax.text(x + bw/2, y0 + 0.22 + bh - 0.16, '', ha='center')  # spacer
            x += bw + gap

    arrow(ax, (6.1, 5.5), (6.1, 4.95), color='#333', lw=2.6)   # rel -> sim
    arrow(ax, (6.1, 3.3), (6.1, 2.85), color='#333', lw=2.6)   # sim -> solve
    ax.text(6.45, 5.22, '依赖', fontsize=9.5, color='#333'); ax.text(6.45, 3.02, '依赖', fontsize=9.5, color='#333')
    ax.text(11.0, 0.95, '禁 inv()·单位后缀·cfg 阈值·legacy bit-exact', fontsize=8.2, color=GRN_E, style='italic', ha='right')
    fig.savefig('%s/arch_layers.png' % D); plt.close(fig)

# ============================================================ 2. 端到端工作流
def fig_workflow():
    fig, ax = plt.subplots(figsize=(13.2, 7.4)); ax.set_xlim(0, 13.2); ax.set_ylim(0, 7.4); ax.axis('off')
    ax.text(6.6, 7.1, '端到端工作流:从注入真值到达标判定', ha='center', fontsize=15.5, fontweight='bold')

    # 仿真内部 (上排, 蓝)
    ax.text(0.2, 6.35, '仿真', fontsize=11, fontweight='bold', color=BLU_E)
    sim = [('render_feature_canvas', '超采样×10\n解析渲染'), ('apply_PSF', '高斯卷积\nσ=σ(z)'),
           ('下采样', '10×10\nbox-average'), ('add_background\n_and_noise', 'bg+噪声\n12bit 量化')]
    x = 1.2; bw = 2.5; bh = 0.95; y = 5.7
    prev = None
    for nm, body in sim:
        box(ax, x, y, bw, bh, '%s\n%s' % (nm, body), fc=BLU, ec=BLU_E, fs=8.8)
        if prev is not None: arrow(ax, (prev, y+bh/2), (x, y+bh/2), color=BLU_E, lw=1.5, ms=10)
        prev = x + bw; x += bw + 0.55
    ax.add_patch(FancyBboxPatch((1.1, 5.55), x-1.1-0.55+0.1, 1.25, boxstyle='round,pad=0.02',
                                facecolor='none', edgecolor=BLU_E, linewidth=1.4, linestyle='--'))
    ax.text((1.1+x-0.45)/2, 6.95, 'simulate_feature_patch  (每 round×z×frame)', ha='center', fontsize=9, color=BLU_E, style='italic')

    # 主链 (中排, 绿)
    y2 = 3.6; bh2 = 1.0
    chain = [(0.6, 2.0, 'truth.θ 注入', YEL, 'black', '逐 z 真中心\nu_true(z)=N/2+Mθz/p'),
             (2.9, 2.3, 'fit_feature_center', GRN, GRN_E, 'legacy 边缘法 /\nPSF 模板法 (分支)'),
             (5.5, 2.0, 'per_zpoint', GRN, GRN_E, 'N 帧→单 z 均值\nσ_repeat/σ_fit'),
             (7.8, 2.3, 'per_feature_round', GRN, GRN_E, 'WLS 斜率→$\\hat\\theta$\n(偶对称 bias 抵消)'),
             (10.4, 2.0, 'U 合成 + 判定', GRN, GRN_E, 'compute_uncertainty\n→global_synth→verdict')]
    cx = []
    for x0, w, title, fc, ec, body in chain:
        box(ax, x0, y2, w, bh2, '%s\n%s' % (title, body), fc=fc, ec=ec, fs=9.0, bold=False)
        cx.append((x0, x0+w))
    for i in range(len(cx)-1):
        arrow(ax, (cx[i][1], y2+bh2/2), (cx[i+1][0], y2+bh2/2), color=GRN_E, lw=2.0)
    # 仿真排 -> fit
    arrow(ax, (x-0.45-1.0, 5.55), (4.05, y2+bh2), color=BLU_E, lw=1.8)
    ax.text(4.2, 5.0, 'patch.I_DN', fontsize=8.6, color=BLU_E)

    # 判定输出
    box(ax, 10.4, 1.7, 2.0, 0.8, '$\\hat\\theta$ + U ≤ 0.20 mrad ?\nPass / Fail', fc='#d4edda', ec=GRN_E, fs=9.2, bold=True)
    arrow(ax, (11.4, y2), (11.4, 2.5), color=GRN_E, lw=2.0)

    # 可信度闭环 (下排, 红)
    box(ax, 2.9, 0.5, 7.5, 0.85, 'reliability 可信度闭环:对比已知 truth → bias / κ_θ=std($\\hat\\theta$)/mean(U) / 增益;  nominal MC 证 U 诚实', fc=RED, ec=RED_E, fs=9.2)
    arrow(ax, (8.95, y2), (7.0, 1.35), color=RED_E, lw=1.6, style='-|>')
    ax.text(8.4, 2.05, '验证', fontsize=8.8, color=RED_E)
    fig.savefig('%s/arch_workflow.png' % D); plt.close(fig)

# ============================================================ 3. 算法框架原理
def fig_algo():
    fig, ax = plt.subplots(figsize=(12.6, 4.4)); ax.set_xlim(0, 12.6); ax.set_ylim(0, 4.4); ax.axis('off')
    ax.text(6.3, 4.1, '算法框架:远心度 ↔ 质心随离焦线性平移', ha='center', fontsize=15, fontweight='bold')
    steps = [('双远心镜筒\n主光线残余倾角 θ', YEL),
             ('离焦 z → 质心横移\nΔc = M·θ·z / p', BLU),
             ('扫多 z(±1.5mm,7点)\n每 z 拟合质心 c(z)', BLU),
             ('WLS 拟合斜率\nk = dc/dz', GRN),
             ('$\\hat\\theta$ = sens·k\nsens = p/M = -2.5', GRN),
             ('ISO14253 护带\n$\\hat\\theta$+U ≤ 0.20mrad', '#d4edda')]
    x = 0.4; bw = 1.85; bh = 1.4; y = 1.9
    cx = []
    for body, fc in steps:
        box(ax, x, y, bw, bh, body, fc=fc, ec='#444', fs=9.2, bold=False); cx.append((x, x+bw)); x += bw + 0.18
    for i in range(len(cx)-1):
        arrow(ax, (cx[i][1], y+bh/2), (cx[i+1][0], y+bh/2), color='#444', lw=1.8)
    ax.text(6.3, 1.35, '两套质心估计器:  legacy 边缘法 (gain≈1,默认,可测)   |   PSF 模板法 (救小特征;亚像素 pixel-locking,已 coarse→fine 修)',
            ha='center', fontsize=9.6, color=GRY)
    fig.savefig('%s/arch_algo.png' % D); plt.close(fig)

if __name__ == '__main__':
    fig_layers(); fig_workflow(); fig_algo()
    print('arch figs ->', D)
