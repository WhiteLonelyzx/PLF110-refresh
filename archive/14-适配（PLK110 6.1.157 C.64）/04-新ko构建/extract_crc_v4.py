#!/usr/bin/env python3
# 用 __crc_* 与 linux_banner 的地址 + 本内核 Image 读出模块需要的 35 条 CRC
import struct, io, sys, json

img_path, crc_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(img_path, 'rb').read()
n = len(data)
print('Image %d 字节' % n)

addr = {}
n_crc = 0
for line in io.open(crc_path, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) < 3:
        continue
    try:
        a = int(p[0], 16)
    except ValueError:
        continue
    if p[2].startswith('__crc_'):
        addr[p[2]] = a
        n_crc += 1
    elif p[2] == 'linux_banner' or p[1] == 'linux_banner':
        addr['linux_banner'] = a
print('解析到 __crc_ 符号 %d 个, linux_banner=%s' % (n_crc, hex(addr.get('linux_banner', 0))))

fi = data.find(b'Linux version 6.1.157')
if fi < 0 or 'linux_banner' not in addr:
    print('失败：缺锚点'); sys.exit(1)
delta = addr['linux_banner'] - fi
print('delta = 0x%x' % delta)
s = data.find(b'\x00', fi)
print('镜像内版本串: ' + data[fi:s].decode('utf-8', 'replace'))

def rd32(va):
    o = va - delta
    if o < 0 or o + 4 > n:
        return None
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

c60 = json.load(io.open(r'C:\mtkoc\fw\master_crc.json', encoding='utf-8'))['crcs']
crcs, missing = {}, []
for w in want:
    k = '__crc_' + w
    v = rd32(addr[k]) if k in addr else None
    if v is None:
        missing.append(w); continue
    crcs[w] = v
print()
print('=== 读到的 CRC（对比 C.60）===')
for w in want:
    if w in crcs:
        same = '  与C.60相同' if c60.get(w) == crcs[w] else ''
        print('  %-42s 0x%08x%s' % (w, crcs[w], same if same else ('  (C.60: 0x%08x)' % c60[w] if w in c60 else '  (C.60 无)')))
print()
print('读到 %d/%d 条，缺失 %d 条' % (len(crcs), len(want), len(missing)))
if missing:
    print('缺失: ' + ', '.join(missing))
json.dump({'crcs': crcs, 'count': len(crcs), 'kernel': data[fi:s].decode('utf-8', 'replace'), 'source': img_path},
          io.open(out_path, 'w', encoding='utf-8'), ensure_ascii=False)
print('已输出: ' + out_path)
