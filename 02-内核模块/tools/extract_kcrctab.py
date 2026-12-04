import json, struct, os, sys

KS  = r'D:\一加ACE5竞速版刷机资料\14-紧急救援\屏幕超频\device_dump\kallsyms2.txt'
IMG = r'C:\pt\vmlinux_raw'
OUT = r'D:\一加ACE5竞速版刷机资料\14-紧急救援\屏幕超频\mtk-oc-build\fw\master_crc.json'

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
i = img.find(b'Linux version 6.1.134')
delta = sym['linux_banner'] - i
print('delta =', hex(delta))

def rd32(va):
    off = va - delta
    if off < 0 or off + 4 > len(img):
        return None
    return struct.unpack_from('<I', img, off)[0]

tables = [
    ('ksymtab',       '__start___ksymtab',       '__stop___ksymtab',       '__start___kcrctab',       '__stop___kcrctab'),
    ('ksymtab_gpl',   '__start___ksymtab_gpl',   '__stop___ksymtab_gpl',   '__start___kcrctab_gpl',   '__stop___kcrctab_gpl'),
]
crcs = {}
for tname, ks_s, ks_e, kc_s, kc_e in tables:
    ks_start, ks_stop = sym[ks_s], sym[ks_e]
    kc_start, kc_stop = sym[kc_s], sym[kc_e]
    n_entries = (ks_stop - ks_start) // 12
    n_crcs = (kc_stop - kc_start) // 4
    print('%-12s entries=%d crcs=%d' % (tname, n_entries, n_crcs))
    for name, addr in ksymtab.items():
        if ks_start <= addr < ks_stop:
            idx = (addr - ks_start) // 12
            c = rd32(kc_start + idx * 4)
            if c is not None:
                crcs[name] = c

print('extracted symbol CRCs:', len(crcs))
known = {'__stack_chk_fail': 0xc2c193d2, 'mtk_panel_ext_create': 0x603834bf,
         'lcdinfo_notify': 0x2ed1ba96, 'find_panel_ext': 0x210331d1, 'kfree': 0x037a0cba}
ok = 0
for k, v in known.items():
    g = crcs.get(k)
    if g == v:
        ok += 1
    print('  %-24s expect=0x%08x got=%s %s' % (k, v, ('0x%08x' % g) if g is not None else 'None', 'OK' if g == v else 'FAIL'))
print('sanity: %d/%d matched' % (ok, len(known)))

need = ['drm_mode_copy','drm_mode_equal','kallsyms_lookup_name','kmalloc','kprobe_enable',
        'drm_kms_helper_hotplug_event','drm_kms_helper_connector_hotplug_event']
print()
for m in need:
    g = crcs.get(m)
    print('  %-42s = %s' % (m, ('0x%08x' % g) if g is not None else '*** MISSING ***'))

existing = {}
if os.path.exists(OUT):
    try:
        existing = json.load(open(OUT))
    except Exception:
        pass
merged = dict(existing.get('crcs', {}))
before = len(merged)
for k, v in crcs.items():
    merged.setdefault(k, v)
json.dump({'count': len(merged), 'crcs': merged, 'sources': existing.get('sources', {}),
           'kernel_crcs': len(crcs)}, open(OUT, 'w'), indent=1)
print()
print('master_crc.json: %d -> %d symbols' % (before, len(merged)))
