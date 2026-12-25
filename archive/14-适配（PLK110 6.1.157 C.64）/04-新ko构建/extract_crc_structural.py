#!/usr/bin/env python3
# 结构化提取符号 CRC：定位 __ksymtab_strings -> __ksymtab -> __kcrctab（按名同序、紧邻）
# 用法: extract_crc_structural.py <Image> <out.json> [ref.json 用于验证]
import struct, re, sys, io, json

def u32(d, o): return struct.unpack_from('<I', d, o)[0]
def s32(d, o): return struct.unpack_from('<i', d, o)[0]

img_path, out_path = sys.argv[1], sys.argv[2]
ref_path = sys.argv[3] if len(sys.argv) > 3 else None
data = open(img_path, 'rb').read()
n = len(data)
print('镜像 %d 字节' % n, flush=True)

# 1) 找最长的“可打印 ASCII + NUL”连续区（= __ksymtab_strings）
best = None
for m in re.finditer(rb'[\x20-\x7e\x00]{60000,}', data):
    ln = m.end() - m.start()
    if best is None or ln > best[1] - best[0]:
        best = (m.start(), m.end())
if not best:
    print('没找到字符串区'); sys.exit(1)
bs, be = best
print('字符串区: 0x%x..0x%x (%d 字节)' % (bs, be, be - bs), flush=True)

def name_ok(off):
    if not (bs <= off < be): return False
    b = data[off]
    return (65 <= b <= 90) or (97 <= b <= 122) or b == 95

def entry_ok(o):
    if o + 12 > n: return False
    if not name_ok(o + 4 + s32(data, o + 4)): return False
    v = s32(data, o)
    if not (-80 * 1024 * 1024 <= v <= 80 * 1024 * 1024): return False
    return True

# 2) 在字符串区附近找步长 12 的连续条目（连续 5 项算命中）
lo = max(0, bs - 12 * 1024 * 1024)
hi = min(n - 12, be + 4 * 1024 * 1024)
hits = []
o = lo - (lo % 4)
while o < hi:
    if entry_ok(o) and entry_ok(o + 12) and entry_ok(o + 24) and entry_ok(o + 36) and entry_ok(o + 48):
        hits.append(o)
    o += 4
print('疑似条目起点: %d 个' % len(hits), flush=True)

# 3) 合并成连续数组
arrays = []
for h in hits:
    placed = False
    for a in arrays:
        if a[0] - 12 <= h <= a[1] + 12:
            a[0] = min(a[0], h); a[1] = max(a[1], h); placed = True; break
    if not placed:
        arrays.append([h, h])
# 扩展每个数组边界
final = []
for a in arrays:
    s, e = a
    while s - 12 >= 0 and entry_ok(s - 12): s -= 12
    while e + 12 < n and entry_ok(e + 12): e += 12
    cnt = (e - s) // 12 + 1
    final.append((s, e, cnt))
final.sort(key=lambda x: -x[2])
print('候选数组（按大小）:', flush=True)
for s, e, c in final[:6]:
    print('  start=0x%x end=0x%x 条目=%d  (kcrctab -> 0x%x)' % (s, e, c, e + 12), flush=True)

# 4) 取最大的两个数组（非 GPL + GPL），其 kcrctab 紧跟在各自之后
crc_map = {}
for s, e, c in final[:2]:
    kc = e + 12
    if kc + 4 * c > n:
        continue
    for i in range(c):
        nm_off = s + 12 * i + 4 + s32(data, s + 12 * i + 4)
        en = data.find(b'\x00', nm_off, nm_off + 200)
        if en < 0: continue
        nm = data[nm_off:en].decode('utf-8', 'replace')
        crc_map[nm] = u32(data, kc + 4 * i)
    print('数组 0x%x: %d 个符号已读取（累计 %d）' % (s, c, len(crc_map)), flush=True)

print('共提取 %d 个符号 CRC' % len(crc_map), flush=True)
json.dump({'crcs': crc_map, 'source': img_path, 'count': len(crc_map)},
          io.open(out_path, 'w', encoding='utf-8'), ensure_ascii=False)

# 5) 用参考表验证
if ref_path:
    ref = json.load(io.open(ref_path, encoding='utf-8')).get('crcs', {})
    common = [k for k in ref if k in crc_map]
    ok = sum(1 for k in common if ref[k] == crc_map[k])
    print('=== 验证：与参考表共有 %d 个符号，CRC 一致 %d 个 (%.1f%%) ===' % (len(common), ok, 100.0 * ok / max(1, len(common))), flush=True)
    bad = [k for k in common if ref[k] != crc_map[k]][:10]
    if bad:
        print('  不一致示例:')
        for k in bad:
            print('    %-28s ref=0x%08x got=0x%08x' % (k, ref[k], crc_map[k]), flush=True)
