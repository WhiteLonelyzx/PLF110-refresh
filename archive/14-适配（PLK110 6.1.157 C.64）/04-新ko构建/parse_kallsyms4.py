#!/usr/bin/env python3
# kallsyms 解析 v4：廉价预筛 + 倒推 token 表起点 + 名单校验
import struct, sys, io

def u32(d, o): return struct.unpack_from('<I', d, o)[0]
def u64(d, o): return struct.unpack_from('<Q', d, o)[0]

img_path, dump_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
img = open(img_path, 'rb').read()
print('镜像 %d 字节' % len(img), flush=True)

names_oracle = []
for line in io.open(dump_path, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) >= 3: names_oracle.append(p[2])
    elif len(p) == 2: names_oracle.append(p[1])
N = len(names_oracle)
print('名单 N=%d 前3=%s' % (N, names_oracle[:3]), flush=True)

def valid_tbl(ts, idx, ip):
    if ts < 0: return False
    for i in range(256):
        s = ts + idx[i]
        if s < ts or s >= ip: return False
        e = img.find(b'\x00', s, ip + 1)
        if e < 0: return False
        if i < 255 and e >= ts + idx[i + 1]: return False
    return True

cands = []
pos = img.find(b'\x00\x00')
n_hits = 0
while pos >= 0:
    if pos >= 600:
        # 廉价预筛：idx[1] 合理、idx[2] >= idx[1]、idx[3] >= idx[2]
        i1 = img[pos + 2] | (img[pos + 3] << 8)
        i2 = img[pos + 4] | (img[pos + 5] << 8)
        i3 = img[pos + 6] | (img[pos + 7] << 8)
        if 1 <= i1 <= 4096 and i2 >= i1 and i3 >= i2:
            idx = struct.unpack_from('<256H', img, pos)
            if idx[0] == 0:
                mx = max(idx)
                if 64 <= mx <= 24000:
                    inc = sum(1 for a, b in zip(idx, idx[1:]) if b >= a)
                    if inc >= 250:
                        for k in range(1, 301):
                            ts = pos - mx - k
                            if valid_tbl(ts, idx, pos):
                                cands.append((ts, pos))
                                print('  候选: tbl=0x%x idx=0x%x len=%d' % (ts, pos, mx + k), flush=True)
                                break
    pos = img.find(b'\x00\x00', pos + 2)
    n_hits += 1
    if n_hits % 2000000 == 0:
        print('  扫描 %d' % n_hits, flush=True)
print('候选总数 %d' % len(cands), flush=True)

def decode(start, end, ts, idx):
    out = []; p = start
    while p < end:
        ln = img[p]; p += 1
        buf = bytearray()
        for _ in range(ln):
            t = img[p]; p += 1
            o = idx[t]
            e = img.find(b'\x00', ts + o, ts + o + 64)
            buf += img[ts + o:e]
        out.append(bytes(buf))
        if len(out) > 900000: break
    return out, p

markers_len = ((N + 255) // 256) * 4
pat = struct.pack('<I', N)
for ts, ip in cands:
    idx = struct.unpack_from('<256H', img, ip)
    ms = ts - 4 * N - markers_len
    if ms <= 0: continue
    p = img.find(pat); tried = 0
    while p >= 0 and tried < 200:
        ns = p + 12 + 4 * N
        if 0 < ns < ms:
            base = u64(img, p + 4 + 4 * N)
            if (base >> 32) == 0xffffffc0:
                tried += 1
                try:
                    syms, consumed = decode(ns, ms, ts, idx)
                except Exception:
                    syms = None
                if syms and len(syms) == N and consumed == ms:
                    same = sum(1 for i in range(min(64, N)) if syms[i].decode('utf-8','replace') == names_oracle[i])
                    print('  命中 ns=0x%x base=0x%x 匹配=%d/64' % (ns, base, same), flush=True)
                    if same >= 56:
                        offs = struct.unpack_from('<%dI' % N, img, p + 4)
                        with io.open(out_path, 'w', encoding='utf-8') as f:
                            for i in range(N):
                                f.write('%016x %s\n' % ((base + offs[i]) & 0xFFFFFFFFFFFFFFFF, syms[i].decode('utf-8','replace')))
                        print('成功 %d 符号 -> %s' % (N, out_path), flush=True)
                        sys.exit(0)
        p = img.find(pat, p + 4)
print('失败', flush=True)
sys.exit(1)
