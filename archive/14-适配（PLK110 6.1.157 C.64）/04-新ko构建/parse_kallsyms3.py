#!/usr/bin/env python3
# kallsyms 解析 v3：正确的 token 表起点倒推 + 用对方名单做标准答案校验
import struct, sys, io

def u32(d, o): return struct.unpack_from('<I', d, o)[0]
def u64(d, o): return struct.unpack_from('<Q', d, o)[0]

img_path, dump_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
img = open(img_path, 'rb').read()
print('镜像 %d 字节' % len(img), flush=True)

names_oracle = []
for line in io.open(dump_path, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) >= 3:
        names_oracle.append(p[2])
    elif len(p) == 2:
        names_oracle.append(p[1])
N = len(names_oracle)
print('名单 N=%d，前 3: %s' % (N, names_oracle[:3]), flush=True)

def valid_token_table(tbl_start, idx, idx_pos):
    if tbl_start < 0: return False
    for i in range(256):
        s = tbl_start + idx[i]
        if s < tbl_start or s >= idx_pos: return False
        e = img.find(b'\x00', s, idx_pos + 1)
        if e < 0: return False
        if i < 255 and e >= tbl_start + idx[i + 1]: return False
    return True

# ---- 找 token_index（放宽条件，标准是 idx[0]=0 且大体递增）----
cands = []
pos = img.find(b'\x00\x00')
scanned = 0
while pos >= 0:
    if pos >= 512:
        idx = struct.unpack_from('<256H', img, pos)
        if idx[0] == 0 and idx[1] < 4096 and idx[2] >= idx[1]:
            mx = max(idx)
            if 64 <= mx <= 24000:
                inc = sum(1 for a, b in zip(idx, idx[1:]) if b >= a)
                if inc >= 250:
                    # 倒推表起点：最后一个 token 的长度未知，试 1..300
                    for k in range(1, 301):
                        ts = pos - mx - k
                        if valid_token_table(ts, idx, pos):
                            cands.append((ts, pos, mx + k))
                            break
    pos = img.find(b'\x00\x00', pos + 2)
    scanned += 1
    if scanned % 500000 == 0:
        print('  扫描 %d, 候选 %d' % (scanned, len(cands)), flush=True)
print('token 表候选: %d' % len(cands), flush=True)
for ts, ip, ln in cands[:8]:
    print('  tbl=0x%x len=%d idx=0x%x' % (ts, ln, ip), flush=True)

def decode_names(start, end, tbl_start, idx):
    out = []
    p = start
    while p < end:
        ln = img[p]; p += 1
        buf = bytearray()
        for _ in range(ln):
            t = img[p]; p += 1
            o = idx[t]
            e = img.find(b'\x00', tbl_start + o, tbl_start + o + 64)
            buf += img[tbl_start + o:e]
        out.append(bytes(buf))
        if len(out) > 800000:
            break
    return out, p

markers_len = ((N + 255) // 256) * 4
pat = struct.pack('<I', N)
for ts, ip, tlen in cands:
    idx = struct.unpack_from('<256H', img, ip)
    markers_start = ts - 4 * N - markers_len
    if markers_start <= 0:
        continue
    print('  试候选 tbl=0x%x: markers_start=0x%x' % (ts, markers_start), flush=True)
    p = img.find(pat)
    hit = 0
    while p >= 0 and hit < 40:
        names_start = p + 12 + 4 * N
        if 0 < names_start < markers_start:
            base = u64(img, p + 4 + 4 * N)
            if (base >> 32) == 0xffffffc0:
                hit += 1
                try:
                    syms, consumed = decode_names(names_start, markers_start, ts, idx)
                except Exception as e:
                    syms = None
                if syms and len(syms) == N and consumed == markers_start:
                    same = sum(1 for i in range(min(64, N))
                               if syms[i].decode('utf-8', 'replace') == names_oracle[i])
                    print('    命中 names_start=0x%x base=0x%x 匹配 %d/64' % (names_start, base, same), flush=True)
                    if same >= 56:
                        offsets = struct.unpack_from('<%dI' % N, img, p + 4)
                        with io.open(out_path, 'w', encoding='utf-8') as f:
                            for i in range(N):
                                f.write('%016x %s\n' % ((base + offsets[i]) & 0xFFFFFFFFFFFFFFFF,
                                                        syms[i].decode('utf-8', 'replace')))
                        print('成功: %d 符号 -> %s' % (N, out_path), flush=True)
                        sys.exit(0)
        p = img.find(pat, p + 4)
print('失败', flush=True)
sys.exit(1)
