#!/usr/bin/env python3
# v5：按 C.60 当年的方法（__ksymtab_<名> 索引 -> __kcrctab 读 4 字节）
import struct, io, sys, json

img_path, sym_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(img_path, 'rb').read()
n = len(data)

sym, ksymtab = {}, {}
for line in io.open(sym_path, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) < 3:
        continue
    try:
        a = int(p[0], 16)
    except ValueError:
        continue
    nm = p[2]
    sym[nm] = a
    if nm.startswith('__ksymtab_') and '[' not in line:
        ksymtab[nm[len('__ksymtab_'):]] = a
print('符号总数 %d ；内核 __ksymtab_<名> 条目 %d' % (len(sym), len(ksymtab)))

need_bounds = ['__start___ksymtab', '__stop___ksymtab', '__start___kcrctab', '__stop___kcrctab',
               '__start___ksymtab_gpl', '__stop___ksymtab_gpl', '__start___kcrctab_gpl', '__stop___kcrctab_gpl']
print('区段边界符号:')
for b in need_bounds:
    print('  %-30s %s' % (b, hex(sym[b]) if b in sym else '缺失'))

if 'linux_banner' not in sym:
    print('缺 linux_banner'); sys.exit(1)

# v5.1 修正：镜像里可能有多处 'Linux version ' 字符串（打印格式串在前、真正的
# linux_banner 在后）。取第一个会让 delta 偏掉，于是所有 CRC 都从错误的文件偏移读取
# （C.64 就是这样错了 35/35，模块报 invalid module format）。这里改成自动挑候选：
# 逐个候选 delta 去解析 __ksymtab 前几个条目，能还原出与 __ksymtab_<名> 符号表一致的
# 名字的那个候选才是对的。
def _pick_banner(data, sym, start_ks, n):
    cands = []
    i = 0
    while True:
        j = data.find(b'Linux version ', i)
        if j < 0:
            break
        cands.append(j)
        i = j + 1
    if not cands:
        return None
    for j in cands:
        delta = sym['linux_banner'] - j
        hits = 0
        for idx in range(6):
            va = start_ks + 12 * idx
            ea = va - delta
            if ea < 0 or ea + 12 > n:
                break
            noff, = struct.unpack_from('<i', data, ea + 4)
            no = va + 4 + noff - delta
            if no < 0 or no >= n:
                break
            nm = data[no:no + 64].split(b'\x00', 1)[0].decode('latin1', 'replace')
            if sym.get('__ksymtab_' + nm) == va:
                hits += 1
        print('  候选 banner 偏移 0x%x -> delta 0x%x，前 6 个符号自检命中 %d/6' % (j, delta, hits))
        if hits == 6:
            return j
    return None

fi = _pick_banner(data, sym, sym['__start___ksymtab'], n)
if fi is None:
    print('找不到能自检通过的 linux_banner 偏移，请检查符号表'); sys.exit(1)
delta = sym['linux_banner'] - fi
print('采用 banner 文件偏移 0x%x，delta = 0x%x' % (fi, delta))

def rd32(va):
    o = va - delta
    if o < 0 or o + 4 > n:
        return None
    return struct.unpack_from('<I', data, o)[0]

tables = [('ksymtab', '__start___ksymtab', '__stop___ksymtab', '__start___kcrctab', '__stop___kcrctab'),
          ('ksymtab_gpl', '__start___ksymtab_gpl', '__stop___ksymtab_gpl',
           '__start___kcrctab_gpl', '__stop___kcrctab_gpl')]
crcs = {}
for tname, ks_s, ks_e, kc_s, kc_e in tables:
    if any(x not in sym for x in (ks_s, ks_e, kc_s, kc_e)):
        print('%s: 边界符号不全，跳过' % tname)
        continue
    ks0, ks1 = sym[ks_s], sym[ks_e]
    kc0, kc1 = sym[kc_s], sym[kc_e]
    ne = (ks1 - ks0) // 12
    nc = (kc1 - kc0) // 4
    print('%-12s entries=%d crcs=%d' % (tname, ne, nc))
    cnt = 0
    for name, a in ksymtab.items():
        if ks0 <= a < ks1:
            idx = (a - ks0) // 12
            c = rd32(kc0 + idx * 4)
            if c is not None:
                crcs[name] = c
                cnt += 1
    print('  取出 %d 条 CRC' % cnt)

print('共 %d 条' % len(crcs))

want = ['module_layout','_printk','copy_from_kernel_nofault','memcpy','memset','scnprintf',
        'mutex_lock','mutex_unlock','drm_kms_helper_hotplug_event',
        'drm_helper_probe_single_connector_modes','register_kprobe','unregister_kprobe',
        'register_kretprobe','unregister_kretprobe','queue_work_on','jiffies','ktime_get',
        'queue_delayed_work_on','cancel_delayed_work_sync','delayed_work_timer_fn',
        'init_timer_key','system_wq','flush_work','__kmalloc','kmalloc_trace','kmalloc_caches',
        'kfree','drm_mode_set_name','drm_mode_probed_add','__list_del_entry_valid',
        '__list_add_valid','param_ops_bool','_raw_spin_lock_irqsave','_raw_spin_unlock_irqrestore',
        '__stack_chk_fail']
c60 = json.load(io.open(r'C:\mtkoc\fw\master_crc.json', encoding='utf-8'))['crcs']
out35, missing = {}, []
print()
print('=== 我们需要的 35 条（对比 C.60）===')
for w in want:
    if w in crcs:
        out35[w] = crcs[w]
        tag = '同 C.60' if c60.get(w) == crcs[w] else ('C.60=0x%08x' % c60[w] if w in c60 else 'C.60 无')
        print('  %-42s 0x%08x   %s' % (w, crcs[w], tag))
    else:
        missing.append(w)
        print('  %-42s *** 缺失 ***' % w)
print()
print('拿到 %d/%d 条' % (len(out35), len(want)))
if missing:
    print('缺失: ' + ', '.join(missing))
json.dump({'crcs': out35, 'all_crcs_count': len(crcs), 'count': len(out35),
           'kernel': data[fi:data.find(b'\x00', fi)].decode('utf-8', 'replace')},
          io.open(out_path, 'w', encoding='utf-8'), ensure_ascii=False)
print('已输出: ' + out_path)
