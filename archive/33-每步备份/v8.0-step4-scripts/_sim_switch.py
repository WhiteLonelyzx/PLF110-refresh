# -*- coding: utf-8 -*-
"""模拟 service.sh 的 145 切换逻辑（旧 vs 新），时间单位：秒。"""
def run(events, debounce, prerecheck, loops=40, period=3, reload_cost=8):
    intent = '144'          # plf110_high_rate
    applied = '144'
    mode165 = '144'
    t = 0.0
    prev_intent = intent
    changed_at = -99
    reloads = 0
    stuck145 = 0.0
    actions = []
    busy_until = 0.0
    ev = sorted(events)
    i = 0
    while t < loops * period:
        # 应用到点的用户操作
        while i < len(ev) and ev[i][0] <= t:
            intent = ev[i][1]
            if intent != prev_intent:
                prev_intent = intent
                changed_at = t
                actions.append((round(t,1), 'tap=' + intent))
            i += 1
        if t < busy_until:
            if mode165 == '145':
                stuck145 += 0.25
            t += 0.25
            continue
        # 防抖
        if debounce and (t - changed_at) < 2:
            t += 0.25
            continue
        if intent == '145' and applied != '145':
            if prerecheck:
                # 重载前再读一次意图（此刻仍然是 145 才继续）
                pass
            actions.append((round(t,1), 'reload#%d' % (reloads+1)))
            reloads += 1
            busy_until = t + reload_cost
            mode165 = '145'
            applied = '145'
            t += 0.25
            continue
        if intent != '145' and mode165 == '145':
            actions.append((round(t,1), 'revert'))
            reloads += 1
            busy_until = t + reload_cost
            mode165 = '144'
            applied = '144'
            t += 0.25
            continue
        if intent == applied:
            pass
        t += period
    return reloads, round(stuck145,1), actions

cases = {
 'A 点145后1秒点144': [(0,'145'), (1,'144')],
 'B 点145后1秒点120后2秒点144': [(0,'145'), (1,'120'), (2,'144')],
 'C 每0.5秒来回点5秒': [(i*0.5, '145' if i%2==0 else '144') for i in range(10)],
}
print('%-28s %-16s %-16s' % ('场景', '旧版(重载次数/停在145秒)', '新版(重载次数/停在145秒)'))
for name, ev in cases.items():
    o = run(ev, False, False)
    n = run(ev, True, True)
    print('%-28s %-16s %-16s' % (name, '%d次 / %.1fs' % (o[0], o[1]), '%d次 / %.1fs' % (n[0], n[1])))
print()
for name, ev in cases.items():
    o = run(ev, False, False); n = run(ev, True, True)
    print('--- ' + name + ' ---')
    print('  旧:', [a for a in o[2]][:8])
    print('  新:', [a for a in n[2]][:8])
