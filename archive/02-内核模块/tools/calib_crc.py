import json, struct, os, sys

KS  = r'D:\一加ACE5竞速版刷机资料\14-紧急救援\屏幕超频\device_dump\kallsyms2.txt'
IMG = r'C:\pt\vmlinux_raw'
MASTER = r'D:\一加ACE5竞速版刷机资料\14-紧急救援\屏幕超频\mtk-oc-build\fw\master_crc.json'

# 1) 载入模块派生的 CRC(干净数据)
mod = json.load(open(MASTER))
modcrcs = mod['crcs']
print('module-derived CRCs:', len(modcrcs))

# 2) kallsyms
sym = {}
ksymtab = {}
with open(KS, 'r', errors='replace') as f:
    for line in f:
        p = line.split()
        if len(p) < 3:
            continue
        try:
            a = int(p[0], 16)
        except ValueError:
            continue
        n = p[2]
        sym[n] = a
        if n.startswith('__ksymtab_'):
            ksymtab[n[len('__ksymtab_'):]] = a

img = open(IMG, 'rb').read()
print('image size:', len(img))

tables = [
    ('ksymtab',     '__start___ksymtab',     '__stop___ksymtab',     '__start___kcrctab',     '__stop___kcrctab'),
    ('ksymtab_gpl', '__start___ksymtab_gpl', '__stop___ksymtab_gpl', '__start___kcrctab_gpl', '__stop___kcrctab_gpl'),
]
out = {}
for tname, ks_s, ks_e, kc_s, kc_e in tables:
    ks_start, ks_stop = sym[ks_s], sym[ks_e]
    kc_start, kc_stop = sym[kc_s], sym[kc_e]
    items = sorted(((addr, name) for name, addr in ksymtab.items() if ks_start <= addr < ks_stop))
    n = (kc_stop - kc_start) // 4
    print('%-12s entries=%d crcs=%d' % (tname, len(items), n))
    # 找连续已知 CRC 的跑段
    known_run = []
    for idx, (addr, name) in enumerate(items):
        c = modcrcs.get(name)
        if c is not None:
            known_run.append((idx, name, c))
            if len(known_run) >= 6:
                break
        else:
            if len(known_run) >= 4:
                break
            known_run = []
    if len(known_run) < 4:
        print('  no calibration run found')
        continue
    base_idx = known_run[0][0]
    pat = b''.join(struct.pack('<I', c) for _, _, c in known_run)
    off = img.find(pat)
    print('  calibration run idx=%d..%d pat_len=%d  found_at=%s' % (base_idx, known_run[-1][0], len(pat), hex(off) if off >= 0 else 'NOT FOUND'))
    if off < 0:
        # 尝试逐对搜索
        pat2 = b''.join(struct.pack('<I', c) for _, _, c in known_run[:2])
        off2 = img.find(pat2)
        print('  2-crc pattern at', hex(off2) if off2 >= 0 else 'NOT FOUND')
        continue
    va_of_first = kc_start + base_idx * 4
    delta = va_of_first - off
    print('  calibrated delta:', hex(delta))
    for idx, (addr, name) in enumerate(items):
        o = (kc_start + idx * 4) - delta
        if 0 <= o and o + 4 <= len(img):
            out[name] = struct.unpack_from('<I', img, o)[0]

print('extracted from kernel image:', len(out))
known = {'__stack_chk_fail': 0xc2c193d2, 'kfree': 0x037a0cba, 'memset': None}
for k, v in known.items():
    if v is None: continue
    g = out.get(k)
    print('  check %-20s expect=0x%08x got=%s %s' % (k, v, ('0x%08x' % g) if g is not None else 'None', 'OK' if g == v else 'FAIL'))

need = ['drm_mode_copy','drm_mode_equal','kallsyms_lookup_name','kmalloc','kprobe_enable',
        'drm_kms_helper_hotplug_event','drm_kms_helper_connector_hotplug_event','strlcpy','snprintf']
for m in need:
    g = out.get(m)
    print('  %-42s = %s' % (m, ('0x%08x' % g) if g is not None else 'MISSING'))

merged = dict(modcrcs)
added = 0
for k, v in out.items():
    if k not in merged:
        added += 1
    merged[k] = v
json.dump({'count': len(merged), 'crcs': merged, 'sources': mod.get('sources', {}), 'kernel_crcs': len(out)},
          open(MASTER, 'w'), indent=1)
print('master_crc.json: %d -> %d (kernel added %d)' % (len(modcrcs), len(merged), added))
