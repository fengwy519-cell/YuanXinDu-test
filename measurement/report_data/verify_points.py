"""Reconstruct ESF sensitivity from rounded photo tables. Requires NumPy."""
import numpy as np
from pathlib import Path
from itertools import product
root = Path(__file__).parent
def read(name):
    return np.genfromtxt(root / (name+'.csv'),delimiter=',',names=True,dtype=None,encoding='utf8')
p,m,s = map(read,['points','pairs','seams'])
z = p['rel_x_mrad'] + 1j*p['rel_y_mrad']
ids = list(100*p['fov'] + p['id'])
def T(v):
    return abs(v[:,None]-v).max()/2
t = T(z)
assert len(set(ids))==79 and len(m)==29 and abs(t-.41914259)<.000008
i,j = ids.index(313),ids.index(715)
assert abs(abs(z[i]-z[j])/2-t)<1e-12 and abs(z.sum())<.0001
print('T',t,'span',np.ptp(p['x_mm']),np.ptp(p['y_mm']))
choices=[]
for k,e in enumerate(s,1):
    rows=m[m['fov_a']==k]
    r=rows['res_x_mrad']+1j*rows['res_y_mrad']
    print(k,r.sum(),np.sqrt(np.mean(abs(r)**2)))
    assert abs(r.sum())<.00005 and abs(np.sqrt(np.mean(abs(r)**2))-e['rms_xy_mrad'])<.00006
    delta=-r[:,None]/(len(r)-1)*(p['fov']>k)
    choices.append(delta)
    for a,b,c in zip(rows,r,delta):
        v=z.copy()
        side=a['representative'].lower()
        v[ids.index(100*a['fov_'+side]+a['id_'+side])]+=b*(-1 if side=='a' else 1)
        assert abs(T(v)-t-a['swap_shift_mrad'])<.00002
        assert abs(T(z+c)-t-a['omit_shift_mrad'])<.00002
v=np.array([z+sum(d) for d in product(*choices)])
g=np.array([T(x) for x in v])
def rms(x):
    return np.sqrt(np.mean((x-t)**2))
out=[min(g),max(g),rms(g),rms(abs(v[:,i]-v[:,j])/2)]
print(len(g),out)
assert len(g)==10800 and np.allclose(out,[.368,.486,.0258,.0200],atol=.00006)
