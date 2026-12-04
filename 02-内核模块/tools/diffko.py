import sys
a = open(r'D:\一加ACE5竞速版刷机资料\14-紧急救援\屏幕超频\oc144_extracted\module_contents\PLF110_144_Mode.ko','rb').read()
b = open(r'C:\mtkoc\out\PLF110_144_Mode.ko','rb').read()
print('len(a)=%d len(b)=%d' % (len(a), len(b)))
n = min(len(a), len(b))
diffs = [i for i in range(n) if a[i] != b[i]]
print('differing bytes: %d of %d (%.3f%%)' % (len(diffs), n, 100.0*len(diffs)/n))
if diffs:
    # 分组连续区间
    groups = []
    s = diffs[0]; p = diffs[0]
    for i in diffs[1:]:
        if i == p + 1:
            p = i
        else:
            groups.append((s, p)); s = i; p = i
    groups.append((s, p))
    print('diff ranges: %d' % len(groups))
    for g in groups[:12]:
        seg = a[g[0]:g[1]+1]
        seg2 = b[g[0]:g[1]+1]
        try:
            ta = seg.decode('ascii'); tb = seg2.decode('ascii')
            print('  [0x%x-0x%x] %r -> %r' % (g[0], g[1], ta, tb))
        except Exception:
            print('  [0x%x-0x%x] (binary) %s -> %s' % (g[0], g[1], seg[:20].hex(), seg2[:20].hex()))
    if len(groups) > 12:
        print('  ... (%d more ranges)' % (len(groups)-12))
