# -*- coding: utf-8 -*-
import sys
io = sys.stdout
def run(events, debounce=True, prerecheck=True, interrupt=True, period=3, reload_cost=8):
    intent='144'; applied='144'; mode165='144'
    t=0.0; prev='144'; changed=-99; reloads=0; stuck=0.0; busy=0.0
    i=0; ev=sorted(events); log=[]
    while t < 40:
        while i < len(ev) and ev[i][0] <= t:
            intent=ev[i][1]
            if intent!=prev:
                prev=intent; changed=t; log.append((round(t,1),'tap='+intent))
            i+=1
        if t < busy:
            if mode165=='145':
                stuck += 0.25
                if interrupt and intent != '145':
                    # 每秒检查一次 -> 1 秒内跳出
                    if abs((t*4)%4)<1: busy = t  # 提前结束
            t+=0.25; continue
        if debounce and (t-changed)<2:
            t+=0.25; continue
        if intent=='145' and applied!='145':
            log.append((round(t,1),'reload')); reloads+=1
            busy=t+reload_cost; mode165='145'; applied='145'; t+=0.25; continue
        if intent!='145' and mode165=='145':
            log.append((round(t,1),'revert')); reloads+=1
            busy=t+reload_cost; mode165='144'; applied='144'; t+=0.25; continue
        t+=period
    return reloads, round(stuck,1), log

for name, ev in {
 'D 点145 后在重载中(3s)点144': [(0,'145'),(3,'144')],
 'E 点145 稳定后(10s)点144':    [(0,'145'),(10,'144')],
}.items():
    for tag, kw in [('旧(无中断)', dict(debounce=False,prerecheck=False,interrupt=False)),
                    ('新(防抖+中断)', dict(debounce=True,prerecheck=True,interrupt=True))]:
        r = run(ev, **kw)
        print('%-30s %-14s 重载%d次  145可见%.1fs' % (name, tag, r[0], r[1]))
