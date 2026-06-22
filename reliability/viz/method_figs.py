#!/usr/bin/env python3
# method_figs.py — 单帧质心估计两条路径的可视化介绍: legacy 边缘法 vs PSF 模板法
#   python3 reliability/viz/method_figs.py  →  results/figs/method_legacy_vs_template.png
#
# 与 arch_figs / report_figs 同字体栈与配色。图中合成影像仅作示意 (简化渲染),
# 不替代真实 simulate_feature_patch; 科学结论 (gain / U / pixel-locking) 取自
# results/SIMULATION_RESULTS.md 与 ERROR_LOG.md。
import os
import numpy as np
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch, Circle

# ---------- 字体 (与 arch_figs 一致) ----------
for fp in ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc',
           '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc']:
    if os.path.exists(fp):
        font_manager.fontManager.addfont(fp)
        plt.rcParams['font.family'] = font_manager.FontProperties(fname=fp).get_name()
        break
plt.rcParams.update({'axes.unicode_minus': False, 'savefig.dpi': 175})

BLU, BLU_E = '#eef2fb', '#4c72b0'      # legacy 边缘法
ORG, ORG_E = '#fdeBD8'.lower(), '#dd8452'  # PSF 模板法
GRN_E, RED_E, GRY, YEL = '#55a868', '#c44e52', '#555555', '#fff3cd'

# ============================================================ 合成影像工具
def gaussian_blur(img, sigma):
    """numpy 可分离高斯模糊 (无 scipy 依赖)。"""
    if sigma <= 0:
        return img.copy()
    rad = max(1, int(np.ceil(3 * sigma)))
    x = np.arange(-rad, rad + 1)
    k = np.exp(-(x ** 2) / (2 * sigma ** 2)); k /= k.sum()
    out = np.apply_along_axis(lambda m: np.convolve(m, k, mode='same'), 1, img)
    out = np.apply_along_axis(lambda m: np.convolve(m, k, mode='same'), 0, out)
    return out

def concentric_mask(N, c, R):
    """7 环同心圆 → 4 暗环带 / 3 亮环带 + 亮背景 (1=亮, 0=暗)。R 为 7 个边缘半径(px)。"""
    yy, xx = np.mgrid[0:N, 0:N]
    r = np.hypot(xx - c, yy - c)
    img = np.ones((N, N))                       # 亮背景
    dark = (r < R[0]) | ((r > R[1]) & (r < R[2])) | \
           ((r > R[3]) & (r < R[4])) | ((r > R[5]) & (r < R[6]))
    img[dark] = 0.12
    return img, r

def render_target(N, c, R, sigma, noise=0.0, seed=0):
    img, _ = concentric_mask(N, c, R)
    img = gaussian_blur(img, sigma)
    if noise > 0:
        rng = np.random.default_rng(seed)
        img = img + noise * rng.standard_normal(img.shape)
    return np.clip(img, 0, 1)

# 几何 (A2 比例缩放进 220px 画布): 边缘半径(px)
N = 220; C = (N - 1) / 2.0
Rpx = np.array([6.2, 12.5, 25.0, 28.1, 46.9, 48.4, 92.0])  # 示意 (A2-like, 外环内缩以留边)

def panel(fig, rect):
    ax = fig.add_axes(rect); ax.set_xticks([]); ax.set_yticks([])
    for s in ax.spines.values():
        s.set_visible(False)
    return ax

# ============================================================ 主图
def fig_methods():
    fig = plt.figure(figsize=(14.2, 9.6))
    bg = fig.add_axes([0, 0, 1, 1]); bg.set_xlim(0, 1); bg.set_ylim(0, 1); bg.axis('off')

    def box(x, y, w, h, text, fc='white', ec='black', fs=9.2, lw=1.1, bold=False, ha='center'):
        bg.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0.006,rounding_size=0.012',
                                    facecolor=fc, edgecolor=ec, linewidth=lw, transform=bg.transData))
        tx = x + w / 2 if ha == 'center' else x + 0.012
        bg.text(tx, y + h / 2, text, ha=ha, va='center', fontsize=fs,
                fontweight='bold' if bold else 'normal', color='black', linespacing=1.5)

    def arrow(p1, p2, color='#444', lw=1.7, ms=11):
        bg.add_patch(FancyArrowPatch(p1, p2, arrowstyle='-|>', mutation_scale=ms,
                                     color=color, lw=lw, shrinkA=1, shrinkB=1))

    # ---- 标题 + 列头 ----
    bg.text(0.5, 0.965, '单帧质心估计的两条路径：legacy 边缘法  vs  PSF 模板法',
            ha='center', fontsize=17, fontweight='bold')
    bg.text(0.5, 0.935, '同一张「亮场背景 + 暗特征」图像 → 估计亚像素中心 (u_c, v_c) ± σ；'
                        '两法适用域互补，由 cfg.estimator_mode 切换',
            ha='center', fontsize=10.3, color=GRY)
    box(0.025, 0.875, 0.46, 0.045, 'legacy 边缘法   fit_concentric_center / fit_crosshair_center',
        fc=BLU, ec=BLU_E, fs=11.5, bold=True)
    box(0.515, 0.875, 0.46, 0.045, 'PSF 模板前向模型法   fit_template_center  (varpro + QR + LM)',
        fc=ORG, ec=ORG_E, fs=11.5, bold=True)
    bg.plot([0.5, 0.5], [0.04, 0.86], color='#cccccc', lw=1.2, ls='--')

    # 影像行几何 (figure fraction)
    iy, ih, iw = 0.625, 0.205, 0.135
    lx = [0.038, 0.183, 0.328]      # legacy 三联
    rx = [0.528, 0.673, 0.818]      # 模板 三联

    # ================= legacy 列: 在焦 → 径向边缘 → 拟合 =================
    img_focus = render_target(N, C, Rpx, sigma=0.9, noise=0.02, seed=1)

    a1 = panel(fig, [lx[0], iy, iw, ih]); a1.imshow(img_focus, cmap='gray', vmin=0, vmax=1)
    a1.set_title('① 输入：在焦图像\nσ_PSF≈0.9 px (边缘锐利)', fontsize=9.0)

    a2 = panel(fig, [lx[1], iy, iw, ih]); a2.imshow(img_focus, cmap='gray', vmin=0, vmax=1)
    # 径向采样射线 + 边缘点
    for th in np.linspace(0, 2 * np.pi, 16, endpoint=False):
        a2.plot([C, C + 105 * np.cos(th)], [C, C + 105 * np.sin(th)],
                color='#3aa0ff', lw=0.6, alpha=0.55)
    for th in np.linspace(0, 2 * np.pi, 28, endpoint=False):
        for R in Rpx:
            a2.plot(C + R * np.cos(th), C + R * np.sin(th), '.', color='#ff4d4d', ms=2.4)
    a2.plot(C, C, '+', color='#22ff22', ms=12, mew=2)
    a2.set_xlim(0, N); a2.set_ylim(N, 0)
    a2.set_title('② 径向梯度边缘\n720 角 × 7 环 + 抛物线亚像素', fontsize=9.0)

    a3 = panel(fig, [lx[2], iy, iw, ih]); a3.imshow(img_focus, cmap='gray', vmin=0, vmax=1)
    for R in Rpx:
        a3.add_patch(Circle((C, C), R, fill=False, ec='#ffd21a', lw=1.0, ls='--'))
    a3.plot(C, C, '+', color='#22ff22', ms=14, mew=2.2)
    a3.set_xlim(0, N); a3.set_ylim(N, 0)
    a3.set_title('③ LM 拟合圆心 + 标度\n3σ 剔除 → QR 协方差 → σ_c', fontsize=9.0)

    arrow((lx[0] + iw + 0.003, iy + ih / 2), (lx[1] - 0.003, iy + ih / 2), color=BLU_E)
    arrow((lx[1] + iw + 0.003, iy + ih / 2), (lx[2] - 0.003, iy + ih / 2), color=BLU_E)

    # ================= 模板 列: 大离焦 → 渲染模板 → 前向拟合 =================
    img_def = render_target(N, C, Rpx, sigma=13.0, noise=0.015, seed=2)
    templ   = render_target(N, C, Rpx, sigma=13.0, noise=0.0, seed=0)   # 干净模板 (1-暗)

    b1 = panel(fig, [rx[0], iy, iw, ih]); b1.imshow(img_def, cmap='gray', vmin=0, vmax=1)
    b1.set_title('① 输入：大离焦图像\nσ_PSF≈20 px (边缘被抹平)', fontsize=9.0)

    b2 = panel(fig, [rx[1], iy, iw, ih]); b2.imshow(1 - templ, cmap='magma', vmin=0, vmax=1)
    b2.set_title('② 渲染模板 T(u_c,v_c)\nT = 理想 mask 卷积 PSF (PSF 固定)', fontsize=9.0)

    b3 = panel(fig, [rx[2], iy, iw, ih]); b3.imshow(img_def, cmap='gray', vmin=0, vmax=1)
    b3.contour(1 - templ, levels=4, colors='#ff8c1a', linewidths=0.8, alpha=0.9)
    b3.plot(C, C, '+', color='#22ff22', ms=14, mew=2.2)
    b3.set_xlim(0, N); b3.set_ylim(N, 0)
    b3.set_title('③ 前向模型拟合中心\nI ≈ b0+bu·Δu+bv·Δv - a·T', fontsize=9.0)

    arrow((rx[0] + iw + 0.003, iy + ih / 2), (rx[1] - 0.003, iy + ih / 2), color=ORG_E)
    arrow((rx[1] + iw + 0.003, iy + ih / 2), (rx[2] - 0.003, iy + ih / 2), color=ORG_E)

    # ================= 中段: 算法步骤 =================
    box(0.025, 0.398, 0.46, 0.20,
        '思路：检测高频边缘后几何拟合\n\n'
        '· 拟合背景平面 → 取正特征信号 S = B - I\n'
        '· 沿 720 条径向方向取梯度峰 + 抛物线亚像素 → 7 环边缘点\n'
        '· E5/E6 (间距≈1.56 px) 配对边专门处理\n'
        '· LM 同时拟合 圆心(u_c,v_c) + 径向标度；3σ 稳健剔除后重拟合\n'
        '· QR 分解(禁 inv)由雅可比给 2×2 中心协方差 → σ_center\n'
        '· 兜底：环数不足时固定标度做外环 Tier-2 拟合',
        fc='#f7f9fd', ec=BLU_E, fs=9.3, ha='left')

    box(0.515, 0.398, 0.46, 0.20,
        '思路：大 PSF 抹掉边缘，但整体灰度仍含中心信息 → 拟合而非检测\n\n'
        '· PSF σ 由 compute_psf_sigma(z) 固定，不参与拟合\n'
        '· 初值：NCC 粗定位 / 播种 legacy 质心(coarse→fine)\n'
        '· 变量投影 VarPro：外层 LM/lsqnonlin 只优化中心 (u_c,v_c)；\n'
        '   线性 nuisance [b0,bu,bv,a] 内层 QR 投影消去 (a>0=暗特征振幅)\n'
        '· Schur 补(profile 信息矩阵)→ 2×2 协方差 → σ_fit\n'
        '· σ_used = max(κ·σ_fit, σ_mc_floor, σ_model, σ_floor) 保守合成',
        fc='#fdf6f0', ec=ORG_E, fs=9.3, ha='left')

    # ================= 底段: 适用域 / 失效模式 (结论取自 SIMULATION_RESULTS) =================
    box(0.025, 0.055, 0.46, 0.315, '', fc='white', ec=BLU_E, fs=9, lw=1.4)
    bg.text(0.255, 0.347, '适用域与证据 (仿真)', ha='center', fontsize=10.2, fontweight='bold', color=BLU_E)
    bg.text(0.045, 0.300, '【可用】在焦 / 小离焦 (A1·A2 大同心圆)：边缘锐利', fontsize=9.2, color=GRN_E)
    bg.text(0.06, 0.270, 'θ 反算线性无偏到规格点 (0.20→0.205, |bias|<0.006)', fontsize=8.9, color='black')
    bg.text(0.06, 0.243, 'U=0.025 mrad<目标; MC 证 U 诚实 (κ_θ_real<1)', fontsize=8.9, color='black')
    bg.text(0.045, 0.205, '【失效】大离焦 σ_PSF≈20 px ≫ 最小环距 1.56 px', fontsize=9.2, color=RED_E)
    bg.text(0.06, 0.176, '→ 边缘糊掉、检测崩溃 (z=±1.5 仅≥4 环)', fontsize=8.9, color='black')
    bg.text(0.045, 0.138, '【失效】噪声 ≥40 DN：边缘检测失效', fontsize=9.2, color=RED_E)
    bg.text(0.045, 0.097, '★ 当前唯一已验证可信的测量路径', fontsize=9.4, color=GRN_E, fontweight='bold')

    box(0.515, 0.055, 0.46, 0.315, '', fc='white', ec=ORG_E, fs=9, lw=1.4)
    bg.text(0.745, 0.347, '适用域与证据 (仿真)', ha='center', fontsize=10.2, fontweight='bold', color=ORG_E)
    bg.text(0.535, 0.300, '【可用】大离焦/小特征仍出数 (救 A3/A4/B5)', fontsize=9.2, color=GRN_E)
    bg.text(0.55, 0.271, 'θ=0 处 U 小且诚实; 抗噪到 80 DN', fontsize=8.9, color='black')
    bg.text(0.535, 0.232, '【失效】pixel-locking (亚像素锁定)：核心缺陷', fontsize=9.2, color=RED_E)
    bg.text(0.55, 0.203, '规格量级位移仅 0.12 px → 被锁向整数栅格', fontsize=8.9, color='black')
    bg.text(0.55, 0.176, '→ 系统性低估 (0.20→0.008, gain≈0) → 漏检风险', fontsize=8.9, color='black')
    bg.text(0.535, 0.137, '【缓解】coarse→fine：播种 legacy 质心 + LM', fontsize=9.2, color='#b8860b')
    bg.text(0.55, 0.108, '隔离验证 gain 0.13→0.97；全链路效力待补', fontsize=8.9, color='black')
    bg.text(0.55, 0.081, 'A4/B5 (legacy 失败→无种子) 仍锁', fontsize=8.9, color='black')

    out = 'results/figs/method_legacy_vs_template.png'
    os.makedirs('results/figs', exist_ok=True)
    fig.savefig(out, bbox_inches='tight', facecolor='white'); plt.close(fig)
    print('method fig ->', out)

if __name__ == '__main__':
    fig_methods()
