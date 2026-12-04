#!/usr/bin/env python3
# 用“名单顺序 + 镜像 offsets 数组”还原符号地址，再读 __crc_* 得 CRC
# 用法: extract_crc_v2.py <Image> <名单txt(地址可为0)> <out.json>
import struct, io, sys, json

img_path, dump_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(img_path, 'rb').read()
n = len(data)
print('镜像 %d 字节' % n, flush=True)

names = []
for line in io.open(dump_path, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) >= 3:
        names.append(p[2])
    elif len(p) == 2:
        names.append(p[1])
N = len(names)
print('名单 %d 个符号（按地址排序）' % N, flush=True)

# ---- 1) 找 num_syms == N，其后是 N 个 offsets，再是一个内核基址 ----
pat = struct.pack('<I', N)
found = []
pos = data.find(pat)
while pos >= 0:
    if pos % 4 == 0:
        os_ = pos + 4
        oe = os_ + 4 * N
        if oe + 8 <= n:
            base = struct.unpack_from('<Q', data, oe)[0]
            if (base >> 32) == 0xffffffc0 or (base >> 32) == 0xffffff80:
                # 抽检单调性（地址递增）
                a0 = struct.unpack_from('<I', data, os_)[0]
                a1 = struct.unpack_from('<I', data, os_ + 4)[0]
                am = struct.unpack_from('<I', data, os_ + 4 * (N - 1))[0]
                if a0 <= a1 <= am:
                    found.append((pos, os_, oe, base))
    pos = data.find(pat, pos + 4)
print('候选 num_syms 位置: %d' % len(found), flush=True)
for pos, os_, oe, base in found[:5]:
    print('  num_syms@0x%x offs@0x%x base=0x%x' % (pos, os_, base), flush=True)
if not found:
    print('失败：找不到符号表'); sys.exit(1)

pos, os_, oe, base = found[0]
offs = struct.unpack_from('<%dI' % N, data, os_)
addr = {}
for i in range(N):
    addr[names[i]] = (base + offs[i]) & 0xFFFFFFFFFFFFFFFF
print('地址还原完成，例：_text=0x%x  linux_banner=0x%x' % (
    addr.get('_text', 0), addr.get('linux_banner', 0)), flush=True)

# ---- 2) delta：linux_banner 地址 vs 镜像里 "Linux version" 文件偏移 ----
lb = addr.get('linux_banner')
fi = data.find(b'Linux version 6.1.157')
if lb is None or fi < 0:
    print('失败：缺 linux_banner 或用例串'); sys.exit(1)
delta = lb - fi
print('delta = 0x%x' % delta, flush=True)
s = data.find(b'\x00', fi)
print('  镜像内版本串: ' + data[fi:s].decode('utf-8', 'replace'), flush=True)

def rd32(va):
    o = va - delta
    if o < 0 or o + 4 > n:
        return None
    return struct.unpack_from('<I', data, o)[0]

# ---- 3) 读我们需要的 __crc_<sym> ----
want = ['module_layout', '_printk', 'copy_from_kernel_nofault', 'memcpy', 'memset', 'scnprintf',
        'mutex_lock', 'mutex_unlock', 'drm_kms_helper_hotplug_event',
        'drm_helper_probe_single_connector_modes', 'register_kprobe', 'unregister_kprobe',
        'register_kretprobe', 'unregister_kretprobe', 'queue_work_on', 'jiffies', 'ktime_get',
        'queue_delayed_work_on', 'cancel_delayed_work_sync', 'delayed_work_timer_fn',
        'init_timer_key', 'system_wq', 'flush_work', '__kmalloc', 'kmalloc_trace',
        'kmalloc_caches', 'kfree', 'drm_mode_set_name', 'drm_mode_probed_add',
        '__list_del_entry_valid', '__list_add_valid', 'param_ops_bool', '_raw_spin_lock_irqsave',
        '_raw_spin_unlock_irqrestore', '__stack_chk_fail']
crcs, missing = {}, []
for w in want:
    k = '__crc_' + w
    if k not in addr:
        missing.append(w); continue
    v = rd32(addr[k])
    if v is None:
        missing.append(w); continue
    crcs[w] = v
print('读到 %d/%d 个 CRC' % (len(crcs), len(want)), flush=True)
if missing:
    print('  缺失: ' + ', '.join(missing), flush=True)
for k in ['module_layout', 'memcpy', '_printk']:
    if k in crcs:
        print('  %-22s 0x%08x' % (k, crcs[k]), flush=True)
json.dump({'crcs': crcs, 'source': img_path, 'kernel': data[fi:s].decode('utf-8', 'replace'), 'count': len(crcs)},
          io.open(out_path, 'w', encoding='utf-8'), ensure_ascii=False)
print('已输出: ' + out_path, flush=True)
