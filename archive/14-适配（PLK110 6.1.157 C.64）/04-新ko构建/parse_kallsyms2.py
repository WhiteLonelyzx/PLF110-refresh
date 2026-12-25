#!/usr/bin/env python3
# kallsyms 解析 v2：用"已知符号名序列"（对方 dump 的名单）反查镜像里的表并校验
import struct, sys, io

def u32(d, o): return struct.unpack_from('<I', d, o)[0]
def u64(d, o): return struct.unpack_from('<Q', d, o)[0]

img_path, dump_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
img = open(img_path, 'rb').read()
print('镜像: %d 字节' % len(img))

names_oracle = []
for line in io.open(dump_path, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) >= 3:
        names_oracle.append(p[2])
    elif len(p) == 2:
        names_oracle.append(p[1])
N = len(names_oracle)
print('名单文件: N=%d 个符号；前 3 个: %s' % (N, names_oracle[:3]))

# ---- 1) 找 token_index 候选（idx[0]==0，递增，表体全 ASCII）----
cands = []
pos = img.find(b'\x00\x00')
scanned = 0
while pos >= 0 and len(cands) < 30:
    if pos % 2 == 0 and pos >= 600:
        idx = struct.unpack_from('<256H', img, pos)
        if idx[0] == 0 and 1 <= idx[1] <= 200 and idx[2] > idx[1] and idx[3] > idx[2]:
            mx = max(idx)
            if 200 <= mx <= 24000:
                inc = sum(1 for a, b in zip(idx, idx[1:]) if b >= a)
                if inc >= 250:
                    tbl_start = pos - mx
                    if tbl_start >= 0 and all(32 <= b < 127 for b in img[tbl_start:pos]):
                        ok = True
                        for i in range(255):
                            if idx[i] >= mx:
                                ok = False; break
                            e = img.find(b'\x00', tbl_start + idx[i], pos)
                            if e < 0 or e >= tbl_start + idx[i + 1]:
                                ok = False; break
                        if ok:
                            cands.append((mx, tbl_start, pos))
    pos = img.find(b'\x00\x00', pos + 2)
    scanned += 1
    if scanned % 200000 == 0:
        print('  ...已扫描 %d 个 \x00\x00 位置，候选 %d 个' % (scanned, len(cands)), flush=True)
print('token_index 候选: %d 个' % len(cands), flush=True)
for mx, s, p in cands[:8]:
    print('  tbl=0x%x size=%d idx=0x%x' % (s, mx, p))

def decode_names(start, end, tbl_start, idx):
    out = []
    pos = start
    while pos < end:
        ln = img[pos]; pos += 1
        buf = bytearray()
        for _ in range(ln):
            t = img[pos]; pos += 1
            o = idx[t]
            nxt = idx[t + 1] if t < 255 else idx[255] + 64
            e = img.find(b'\x00', tbl_start + o)
            buf += img[tbl_start + o:e]
        out.append(bytes(buf))
    return out, pos

# ---- 2) 用 N 反查 num_syms，再验证名字序列 ----
markers_len = ((N + 255) // 256) * 4
pat = struct.pack('<I', N)
best = None
for mx, tbl_start, idx_pos in cands:
    idx = struct.unpack_from('<256H', img, idx_pos)
    markers_start = tbl_start - 4 * N - markers_len
    if markers_start <= 0:
        continue
    p = img.find(pat)
    while p >= 0:
        names_start = p + 12 + 4 * N
        if 0 < names_start < markers_start:
            base = u64(img, p + 4 + 4 * N)
            if (base >> 32) == 0xffffffc0:
                try:
                    syms, consumed = decode_names(names_start, markers_start, tbl_start, idx)
                except Exception:
                    syms = None; consumed = -1
                if syms and len(syms) == N and consumed == markers_start:
                    same = sum(1 for i in range(min(64, N))
                               if syms[i].decode('utf-8', 'replace') == names_oracle[i])
                    print('  命中: names_start=0x%x base=0x%x 前64名匹配=%d' % (names_start, base, same))
                    if same >= 56:
                        offsets = struct.unpack_from('<%dI' % N, img, p + 4)
                        with io.open(out_path, 'w', encoding='utf-8') as f:
                            for i in range(N):
                                f.write('%016x %s\n' % ((base + offsets[i]) & 0xFFFFFFFFFFFFFFFF,
                                                        syms[i].decode('utf-8', 'replace')))
                        print('成功: %d 个符号 -> %s' % (N, out_path))
                        sys.exit(0)
        p = img.find(pat, p + 4)
print('失败：没有候选通过校验')
sys.exit(1)
