#!/usr/bin/env python3
# v3: 用名单顺序 + 镜像 offsets 表还原地址 -> 读 __crc_* -> CRC
# 布局(CONFIG_KALLSYMS_BASE_RELATIVE=y): kallsyms_offsets[N](u32) | kallsyms_relative_base(u64) | kallsyms_num_syms(u32) | names...
import struct, io, sys, json

img_path, dump_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(img_path, 'rb').read()
n = len(data)
print('镜像 %d 字节' % n, flush=True)

names = []
for line in io.open(dump_path, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) >= 3: names.append(p[2])
    elif len(p) == 2: names.append(p[1])
N = len(names)
print('名单 %d 个符号' % N, flush=True)
pat = struct.pack('<I', N)

def kernel_va(x):
    return (x >> 32) in (0xffffffc0, 0xffffff80, 0xffffffc1)

cands = []
pos = data.find(pat)
while pos >= 0:
    if pos % 4 == 0 and pos >= 4:
        # H1: num_syms 紧随 relative_base 之后
        P = pos
        os_ = P - 8 - 4 * N
        if os_ >= 0:
            base = struct.unpack_from('<Q', data, P - 8)[0]
            if kernel_va(base):
                a0 = struct.unpack_from('<I', data, os_)[0]
                a1 = struct.unpack_from('<I', data, os_ + 4)[0]
                am = struct.unpack_from('<I', data, os_ + 4 * (N - 1))[0]
                if a0 <= a1 and a1 <= am:
                    cands.append(('rel', P, os_, base))
    pos = data.find(pat, pos + 4)
print('候选: %d' % len(cands), flush=True)
for t, P, os_, base in cands[:5]:
    print('  %s num_syms@0x%x offsets@0x%x base=0x%x' % (t, P, os_, base), flush=True)
if not cands:
    print('失败'); sys.exit(1)

best = None
fi = data.find(b'Linux version 6.1.157')
for t, P, os_, base in cands:
    offs = struct.unpack_from('<%dI' % N, data, os_)
    a = base + offs[names.index('linux_banner')] if 'linux_banner' in names else None
    if a is None or fi < 0:
        continue
    delta = a - fi
    # 自校验：用 delta 反读 _text 附近，确认 -- 这里直接用 linux_banner 串校验
    o = a - delta
    if 0 <= o < n and data[o:o + 13] == b'Linux version':
        best = (t, P, os_, base, offs)
        print('自校验通过: delta=0x%x，linux_banner 处确实是版本串' % delta, flush=True)
        break
if not best:
    print('失败：自校验不过'); sys.exit(1)

t, P, os_, base, offs = best
idx = {nm: i for i, nm in enumerate(names)}
addr = {nm: (base + offs[i]) & 0xFFFFFFFFFFFFFFFF for nm, i in idx.items()}
delta = addr['linux_banner'] - fi
print('符号地址已还原，例: _text=0x%x  lcm_get_modes=%s' % (
    addr.get('_text', 0), hex(addr['lcm_get_modes']) if 'lcm_get_modes' in addr else '无'), flush=True)

def rd32(va):
    o = va - delta
    if o < 0 or o + 4 > n: return None
    return struct.unpack_from('<I', data, o)[0]

want = ['module_layout','_printk','copy_from_kernel_nofault','memcpy','memset','scnprintf',
        'mutex_lock','mutex_unlock','drm_kms_helper_hotplug_event',
        'drm_helper_probe_single_connector_modes','register_kprobe','unregister_kprobe',
        'register_kretprobe','unregister_kretprobe','queue_work_on','jiffies','ktime_get',
        'queue_delayed_work_on','cancel_delayed_work_sync','delayed_work_timer_fn',
        'init_timer_key','system_wq','flush_work','__kmalloc','kmalloc_trace','kmalloc_caches',
        'kfree','drm_mode_set_name','drm_mode_probed_add','__list_del_entry_valid',
        '__list_add_valid','param_ops_bool','_raw_spin_lock_irqsave','_raw_spin_unlock_irqrestore',
        '__stack_chk_fail']
crcs, missing = {}, []
for w in want:
    k = '__crc_' + w
    if k in addr:
        v = rd32(addr[k])
        if v is not None:
            crcs[w] = v
            continue
    missing.append(w)
print('读到 %d/%d 个 CRC' % (len(crcs), len(want)), flush=True)
if missing:
    print('缺失: ' + ', '.join(missing), flush=True)
for k in ['module_layout','memcpy','_printk','register_kprobe','jiffies']:
    if k in crcs:
        print('  %-20s 0x%08x' % (k, crcs[k]), flush=True)
json.dump({'crcs': crcs, 'count': len(crcs), 'source': img_path, 'names_total': N},
          io.open(out_path, 'w', encoding='utf-8'), ensure_ascii=False)
print('已输出: ' + out_path, flush=True)
