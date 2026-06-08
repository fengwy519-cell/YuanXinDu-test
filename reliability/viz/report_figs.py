#!/usr/bin/env python3
# report_figs.py  —  从表征结果生成汇报图 (中文标注)
#
# 数据来自 run_precision_scan / run_precision_compare / run_nominal_validation 的实跑结果
# (硬编码在下方 DATA 区, 改数字即可重生成)。需要 matplotlib + 一个 CJK 字体。
# 用法:  python3 reliability/viz/report_figs.py   →  图存到 output/report_figs/
#
# 七张图:
#   fig1 可交付能力总览 (每 pattern 最佳估计器的 U_k2 + 0.05 目标线)   ← 结论页
#   fig2 模板法救活小特征 (legacy vs 模板 头对头)                      ← 亮点
#   fig3 帧数收敛 A2 (σθ∝1/√N, N_required=5)
#   fig4 不确定度诚实性 (4500-fit MC: κ<1 + 良率)                      ← 可信度背书
#   fig5 单帧定心精度 (px, <0.01)
#   fig6 z 范围权衡 A2 (杠杆 vs 模糊 → ±1.5 最优)
#   fig7 能力总表 (pattern × 估计器 × U × 良率 × 判定)                 ← 结论页

import os
import numpy as np
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.patches import Patch

# ---- CJK 字体 (按需改路径) ----
for fp in ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc',
           '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc']:
    if os.path.exists(fp):
        font_manager.fontManager.addfont(fp)
        plt.rcParams['font.family'] = font_manager.FontProperties(fname=fp).get_name()
        break
plt.rcParams.update({'axes.unicode_minus': False, 'figure.dpi': 150, 'savefig.bbox': 'tight',
                     'axes.grid': True, 'grid.alpha': 0.3, 'font.size': 11})
LEG, TMP, RED, GRN = '#4C72B0', '#DD8452', '#C44E52', '#55A868'
D = 'output/report_figs'; os.makedirs(D, exist_ok=True)

# ================= DATA (改这里) =================
# 精度 vs pattern + 对比 (±1.5mm / 10帧 / 20DN)
CAP = dict(pat=['A1','A2','A3','A4','B5','B3','B1'],
           U=[0.034,0.025,0.033,0.039,0.047,0.167,np.nan],
           est=['legacy','legacy','模板','模板','模板','模板','—'])
CMP = dict(pat=['A3','A4','B5','B3'], leg=[0.078,np.nan,np.nan,np.nan], tmp=[0.033,0.039,0.047,0.167])
NF  = dict(N=[5,10,20,50,100], sth=[0.0172,0.0111,0.0085,0.0047,0.0032], U=[0.0427,0.0250,0.0245,0.0094,0.0065])
MC  = dict(lab=['A3·u','A3·v','A4·u','A4·v','B3·u','B3·v'], kappa=[0.63,0.58,0.46,0.51,0.62,0.73],
           yp=['A3','A4','B3'], yld=[30,14,24])
PX  = dict(pat=['A1','A2','A3'], sf=[0.0014,0.0026,0.0053], sz=[0.00156,0.00270,0.00620])
ZR  = dict(z=[-1.5,-1,-0.5,0,0.5,1,1.5], szm=[0.01709,0.01751,0.00477,0.00270,0.00473,0.02442,0.01197],
           Z=[1.0,1.5], sthZ=[0.0152,0.0111])
# 判定按"能否放行测量非零 θ"口径(U@θ=0 小 ≠ 可测): 仅 legacy A1/A2 可放行;
# 模板 A3/A4/B5 pixel-locking,A3 全链路被压成≈0(0.20→0.008),coarse→fine 为候选修复待复核,当前不放行。
TBL = [['A1','legacy','0.034','—','已验证可放行 (gain≈1)'],['A2','legacy','0.025','—','★ 已验证可放行 (最佳)'],
       ['A3','模板','0.033','100%','× 不放行 (候选修复待复核)'],['A4','模板','0.039','47%','× 仍锁 (待无关初值)'],
       ['B5','模板','0.047','—','× 仍锁 (待无关初值)'],['B3','模板','0.167','80%','× U 超标 (不放行)'],
       ['B1/B2/B4','—','—','—','× 失败']]
TBLC = [GRN,GRN,'#E8A0A0','#E8A0A0','#E8A0A0','#E8A0A0','#E8A0A0']
# θ-恢复 (全流水线 MATLAB, 10帧/z): A2 legacy 线性无偏可测;
# A3 模板 全链路锁死≈0(已验证,不放行);a3cand=coarse→fine 候选修复的一次单 seed 全链路(0.182,待复核·非放行)
THR = dict(inj=[0,0.05,0.10,0.15,0.20], a2=[0.0018,0.0462,0.0984,0.1483,0.2050],
           a3=[0.0003,-0.0005,0.0093,0.0114,0.0078],
           a3cand=[0.0024,0.0588,0.0807,0.1212,0.1823])
# pixel-locking 机理 (隔离单帧): 增益随位移升向 1 (蓝点=A3 模板; 规格点 0.20mrad=0.12px)
GN  = dict(th=[0.20,0.50,1.00,2.00], shift=[0.12,0.30,0.60,1.20], hat=[0.139,0.424,0.846,1.861], gain=[0.70,0.85,0.85,0.93])
# 噪声鲁棒性: A2 legacy ≥40DN 崩; A3 模板 U 平 (但 §2 偏置使其无意义)
NZ  = dict(dn=[5,10,20,40,80], a2=[0.022,0.022,0.025,np.nan,np.nan], a3=[0.046,0.032,0.033,0.033,0.041])

def fig1():
    ec = {'legacy':LEG,'模板':TMP,'—':'0.7'}
    fig,ax=plt.subplots(figsize=(8.5,4.8))
    for i,(u,e) in enumerate(zip(CAP['U'],CAP['est'])):
        if np.isnan(u): ax.plot(i,0.012,'x',color=RED,ms=16,mew=3.5); ax.text(i,0.022,'不可用',ha='center',color=RED,fontsize=9.5,fontweight='bold')
        else: ax.bar(i,u,color=ec[e],edgecolor='k',lw=.6,width=.62); ax.text(i,u+0.003,f'{u:.3f}',ha='center',fontsize=9.5)
    ax.axhline(0.05,color=RED,ls='--',lw=1.6); ax.set_xticks(range(7))
    ax.set_xticklabels([f'{p}\n({e})' for p,e in zip(CAP['pat'],CAP['est'])]); ax.set_ylim(0,0.185)
    ax.set_ylabel('远心度扩展不确定度 U  (mrad, k=2)')
    ax.set_title('可交付能力: 每 pattern 最佳估计器下的 U(θ)   ±1.5mm / 10 帧 / 20DN',fontweight='bold')
    ax.legend(handles=[Patch(fc=LEG,label='legacy 边缘法'),Patch(fc=TMP,label='PSF 模板法'),plt.Line2D([0],[0],color=RED,ls='--',label='U 目标 0.05')],loc='upper left')
    ax.text(0.42,0.82,'U@θ=0 小 ≠ 可测\n仅 legacy A1·A2 可测非零θ\n模板 A3/A4/B5 pixel-locking 低估',transform=ax.transAxes,ha='center',va='top',color=RED,fontweight='bold',fontsize=11,bbox=dict(fc='white',ec=RED,alpha=.85))
    fig.savefig(f'{D}/fig1_可交付能力总览.png'); plt.close(fig)

def fig2():
    p,leg,tmp=CMP['pat'],CMP['leg'],CMP['tmp']; fig,ax=plt.subplots(figsize=(8,4.8)); w=.36
    for i in range(len(p)):
        if np.isnan(leg[i]): ax.bar(i-w/2,0.05,w,color='none',edgecolor=RED,hatch='//',lw=1.2); ax.text(i-w/2,0.052,'legacy\n失败',ha='center',color=RED,fontsize=8.5)
        else: ax.bar(i-w/2,leg[i],w,color=LEG,edgecolor='k',lw=.6); ax.text(i-w/2,leg[i]+0.003,f'{leg[i]:.3f}',ha='center',fontsize=9)
        ax.bar(i+w/2,tmp[i],w,color=TMP,edgecolor='k',lw=.6); ax.text(i+w/2,tmp[i]+0.003,f'{tmp[i]:.3f}',ha='center',fontsize=9)
    ax.axhline(0.05,color=RED,ls='--',lw=1.6); ax.set_xticks(range(len(p))); ax.set_xticklabels(p); ax.set_ylim(0,0.185)
    ax.set_ylabel('U(θ)  (mrad, k=2)'); ax.set_title('模板法救活小特征/大离焦   ±1.5mm 同条件对比',fontweight='bold')
    ax.legend(handles=[Patch(fc=LEG,label='legacy 边缘法'),Patch(fc=TMP,label='PSF 模板法'),plt.Line2D([0],[0],color=RED,ls='--',label='U 目标 0.05')],loc='upper left')
    fig.savefig(f'{D}/fig2_模板救活小特征.png'); plt.close(fig)

def fig3():
    N=np.array(NF['N']); s=np.array(NF['sth']); U=np.array(NF['U'])
    fig,(a1,a2)=plt.subplots(1,2,figsize=(11,4.4))
    a1.loglog(N,s,'o-',color=LEG,lw=2,ms=7,label='σθ 实测'); a1.loglog(N,s[1]*np.sqrt(10)/np.sqrt(N),'--',color='gray',label='1/√N 参考')
    a1.set_xlabel('每 z 帧数 N'); a1.set_ylabel('σθ (mrad, k=1)'); a1.set_title('A2: 远心度精度 ∝ 1/√N',fontweight='bold'); a1.legend(); a1.grid(True,which='both',alpha=.3)
    a2.semilogx(N,U,'s-',color=TMP,lw=2,ms=7); a2.axhline(0.05,color=RED,ls='--',lw=1.6,label='U 目标 0.05'); a2.axvline(5,color=GRN,ls=':',lw=1.5); a2.text(5.3,0.032,'N_required=5',color=GRN,fontsize=10)
    for n,u in zip(N,U): a2.text(n,u+0.0015,f'{u:.3f}',ha='center',fontsize=8.5)
    a2.set_xlabel('每 z 帧数 N'); a2.set_ylabel('U(θ) (mrad, k=2)'); a2.set_ylim(0,0.05); a2.set_title('A2: 5 帧即达 U<0.05',fontweight='bold'); a2.legend()
    fig.savefig(f'{D}/fig3_帧数收敛_A2.png'); plt.close(fig)

def fig4():
    fig,(a1,a2)=plt.subplots(1,2,figsize=(11,4.4))
    a1.bar(range(6),MC['kappa'],color=GRN,edgecolor='k',lw=.6); a1.axhline(1,color=RED,ls='--',lw=1.6,label='诚实门槛 κ=1')
    for i,k in enumerate(MC['kappa']): a1.text(i,k+0.02,f'{k:.2f}',ha='center',fontsize=9)
    a1.set_xticks(range(6)); a1.set_xticklabels(MC['lab']); a1.set_ylim(0,1.15); a1.set_ylabel('κθ_real = std(θ)/mean(U)'); a1.set_title('U(θ) 诚实性: κ<1 ⇒ 不低估 (全过)',fontweight='bold'); a1.legend()
    a2.bar(MC['yp'],MC['yld'],color=[GRN,'#E0A030',TMP],edgecolor='k',lw=.6); a2.axhline(30,color='gray',ls=':',lw=1.2)
    for i,v in enumerate(MC['yld']): a2.text(i,v+0.5,f'{v}/30 ({v/30*100:.0f}%)',ha='center',fontsize=9.5)
    a2.set_ylabel('成功反算相位数 (共 30)'); a2.set_ylim(0,34); a2.set_title('良率: A3 满 · B3 80% · A4 仅 47%',fontweight='bold')
    fig.savefig(f'{D}/fig4_不确定度诚实性_MC.png'); plt.close(fig)

def fig5():
    p,sf,sz=PX['pat'],PX['sf'],PX['sz']; fig,ax=plt.subplots(figsize=(7,4.4)); w=.36; x=np.arange(3)
    ax.bar(x-w/2,sf,w,color=LEG,edgecolor='k',lw=.6,label='σ_frame 单帧'); ax.bar(x+w/2,sz,w,color=TMP,edgecolor='k',lw=.6,label='σ_zmean 单Z(10帧)')
    for i in range(3): ax.text(i-w/2,sf[i]+1e-4,f'{sf[i]:.4f}',ha='center',fontsize=8.5); ax.text(i+w/2,sz[i]+1e-4,f'{sz[i]:.4f}',ha='center',fontsize=8.5)
    ax.set_xticks(x); ax.set_xticklabels(p); ax.set_ylabel('质心精度 (pix)'); ax.set_title('单帧定心精度 (z=0): 全部 < 0.01 px',fontweight='bold'); ax.legend()
    fig.savefig(f'{D}/fig5_单帧定心精度_px.png'); plt.close(fig)

def fig6():
    z=np.array(ZR['z']); szm=np.array(ZR['szm']); fig,(a1,a2)=plt.subplots(1,2,figsize=(11,4.4))
    a1.plot(z,szm,'o-',color=LEG,lw=2,ms=6); a1.set_xlabel('离焦 z (mm)'); a1.set_ylabel('σ_zmean (px)'); a1.set_title('A2: 单Z 精度随离焦退化',fontweight='bold')
    a2.plot(ZR['Z'],ZR['sthZ'],'s-',color=TMP,lw=2,ms=9)
    for zz,ss in zip(ZR['Z'],ZR['sthZ']): a2.text(zz,ss+0.0004,f'{ss:.4f}',ha='center',fontsize=9.5)
    a2.set_xlabel('对称扫描半幅 |z|≤Z (mm)'); a2.set_ylabel('σθ (mrad)'); a2.set_xticks([1.0,1.5]); a2.set_ylim(0.009,0.017); a2.set_title('杠杆 √Szz 胜出 → ±1.5 最优',fontweight='bold')
    fig.savefig(f'{D}/fig6_z范围权衡_A2.png'); plt.close(fig)

def fig7():
    fig,ax=plt.subplots(figsize=(9.2,4.2)); ax.axis('off')
    t=ax.table(cellText=TBL,colLabels=['Pattern','推荐估计器','U@θ=0 (k=2)','MC良率@θ=0','判定(能否放行)'],cellLoc='center',loc='center',colWidths=[.12,.16,.16,.14,.32])
    t.auto_set_font_size(False); t.set_fontsize(11); t.scale(1,1.7)
    for j in range(5): c=t[0,j]; c.set_facecolor('#34495E'); c.set_text_props(color='w',fontweight='bold')
    for i in range(7):
        for j in range(5):
            t[i+1,j].set_facecolor(TBLC[i])
            if j==4: t[i+1,j].set_text_props(fontweight='bold')
    ax.set_title('远心度测量 — pattern 能力总表  (±1.5mm / 10 帧 / 20DN, U 目标 0.05 mrad)',fontweight='bold',fontsize=12,pad=14)
    ax.text(0.5,-0.13,'注: U@θ=0 与 MC良率@θ=0 是「零远心度」指标(只证 θ=0 下拟合成功+U 诚实),'
            '是放行的必要非充分条件;放行由「判定」列(能否测非零 θ)决定。\n'
            'legacy A1/A2 未参与该模板 MC → 良率「—」;A3 良率 100%@θ=0 但仍不放行(非零 θ 被 pixel-locking 压成≈0)。',
            transform=ax.transAxes,ha='center',va='top',fontsize=8.4,color='#555')
    fig.savefig(f'{D}/fig7_能力总表.png'); plt.close(fig)

def fig8():
    # 左: θ-恢复 (legacy 可测; A3 模板 全链路锁死≈0=已验证不放行; 候选修复 0.182 待复核); 右: pixel-locking 指纹
    inj=np.array(THR['inj']); fig,(a1,a2)=plt.subplots(1,2,figsize=(11.5,4.6))
    a1.plot([0,0.21],[0,0.21],'--',color='gray',lw=1.4,label='理想 y=x')
    a1.plot(inj,THR['a2'],'o-',color=LEG,lw=2,ms=7,label='A2 legacy (gain≈1, 可放行)')
    a1.plot(inj,THR['a3'],'s-',color=RED,lw=2,ms=7,label='A3 模板 全链路 (锁死≈0, 不放行)')
    a1.plot(inj,THR['a3cand'],'x:',color='#cc9966',lw=1.5,ms=7,label='A3 候选修复 (单seed, 待复核·非放行)')
    a1.annotate('候选修复\n(待全链路复核)', xy=(0.20,0.182), xytext=(0.075,0.168), fontsize=8, color='#aa7744',
                arrowprops=dict(arrowstyle='->',color='#cc9966',lw=1.1))
    a1.axvline(0.20,color=RED,ls=':',lw=1.3); a1.text(0.20,0.012,'规格 0.20',color=RED,ha='right',rotation=90,fontsize=9)
    a1.set_xlabel('注入 θ (mrad)'); a1.set_ylabel(r'反算 $\hat{\theta}$ (mrad)'); a1.set_xlim(0,0.215); a1.set_ylim(-0.02,0.215)
    a1.set_title('θ-恢复: 仅 legacy(A2)可放行;模板 A3 全链路锁死≈0',fontweight='bold'); a1.legend(loc='upper left',fontsize=8)
    sh=np.array(GN['shift']); g=np.array(GN['gain'])
    a2.axhline(1.0,color='gray',ls='--',lw=1.4,label='理想增益=1')
    a2.plot(sh,g,'D-',color=TMP,lw=2,ms=8)
    for x,y,th in zip(sh,g,GN['th']): a2.annotate(f'{y:.2f}\n(θ={th})',(x,y),textcoords='offset points',xytext=(0,-26),ha='center',fontsize=8.5)
    a2.axvline(0.12,color=RED,ls=':',lw=1.3); a2.text(0.12,0.55,'规格 0.20mrad\n=0.12px (锁定区)',color=RED,ha='left',fontsize=9)
    a2.set_xlabel('最大质心位移 (px)'); a2.set_ylabel(r'模板增益 $\hat{\theta}/\theta$'); a2.set_xlim(0,1.3); a2.set_ylim(0.5,1.05)
    a2.set_title('机理 (H2): 位移越小增益越低 → 初值锁定',fontweight='bold'); a2.legend(loc='lower right')
    fig.suptitle('pixel-locking: A3 全链路锁死≈0(不放行);coarse→fine 候选修复待复核 · 当前唯一可放行路径=legacy',fontweight='bold',fontsize=11.5)
    fig.savefig(f'{D}/fig8_theta恢复_legacy_vs_模板.png'); plt.close(fig)

def fig9():
    dn=np.array(NZ['dn']); fig,ax=plt.subplots(figsize=(7.5,4.6))
    ax.plot(dn,NZ['a2'],'o-',color=LEG,lw=2,ms=7,label='A2 legacy (≥40DN 崩)')
    ax.plot(dn,NZ['a3'],'s-',color=TMP,lw=2,ms=7,label='A3 模板 (抗噪但 §2 偏置→无意义)')
    ax.axhline(0.05,color=RED,ls='--',lw=1.6,label='U 目标 0.05')
    for x,y in zip(dn,NZ['a2']):
        if np.isnan(y): ax.text(x,0.052,'崩',color=RED,ha='center',fontsize=10,fontweight='bold')
    ax.set_xscale('log'); ax.set_xticks(dn); ax.set_xticklabels(dn)
    ax.set_xlabel('噪声 σ (DN)'); ax.set_ylabel('U(θ) (mrad, k=2)'); ax.set_ylim(0,0.06)
    ax.set_title('噪声鲁棒性: A2 须控 SNR (≤30DN); 模板抗噪但低估 θ',fontweight='bold'); ax.legend(loc='upper left')
    fig.savefig(f'{D}/fig9_噪声鲁棒性.png'); plt.close(fig)

if __name__ == '__main__':
    for f in (fig1,fig2,fig3,fig4,fig5,fig6,fig7,fig8,fig9): f()
    print('图已生成 →', D)
