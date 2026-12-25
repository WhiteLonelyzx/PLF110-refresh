#!/usr/bin/env python3
"""Extract kallsyms from raw ARM64 kernel Image - improved heuristics."""
import struct, sys

def u32(d, o): return struct.unpack_from('<I', d, o)[0]
def u64(d, o): return struct.unpack_from('<Q', d, o)[0]

def find_token_table(data):
    n = len(data)
    best = []
    # token_index is 512 bytes: 256 u16, each is offset into token table,
    # idx[0]==0, mostly increasing, max < table size (typically < 4096)
    for idx_pos in range(0, n - 512, 2):
        idx = struct.unpack_from('<256H', data, idx_pos)
        if idx[0] != 0:
            continue
        if max(idx) > 8192:
            continue
        inc = sum(1 for a, b in zip(idx, idx[1:]) if b >= a)
        if inc < 200:
            continue
        # token table = 256 NUL-terminated strings ending exactly at idx_pos
        tbl_size = max(idx)
        tbl_start = idx_pos - tbl_size
        if tbl_start < 0:
            continue
        # verify each string terminates within table and index points to string start
        ok = True
        for i, off in enumerate(idx):
            # string at tbl_start+off must end with NUL before next index or table end
            end = data.find(b'\x00', tbl_start + off, tbl_start + tbl_size + 1)
            if end < 0:
                ok = False
                break
            if i + 1 < 256 and end >= tbl_start + idx[i + 1]:
                ok = False
                break
        if ok:
            # score: prefer larger token table (real ones ~ 1000-8000)
            best.append((tbl_size, tbl_start, idx_pos))
    if not best:
        return None
    best.sort(reverse=True)
    return best[:10]

def decode_names(names, token_table, token_index):
    out = []
    pos = 0
    while pos < len(names):
        ln = names[pos]
        pos += 1
        name = []
        for _ in range(ln):
            if pos >= len(names):
                break
            t = names[pos]
            pos += 1
            ti = token_index[t]
            end = token_table.find(b'\x00', ti)
            if end < 0:
                end = len(token_table)
            name.append(token_table[ti:end])
        out.append(b''.join(name))
    return out

def try_parse(data, tbl_start, tbl_size, idx_pos):
    token_table = data[tbl_start:idx_pos]
    token_index = struct.unpack_from('<256H', data, idx_pos)
    # kallsyms layout (relative base):
    #  num_syms:u32, offsets:u32[N], relative_base:u64, names, markers:u32[ceil(N/256)], seqs:u32[N], token_table, token_index
    # so token_table is preceded by seqs (N*4) + markers
    for N in range(5000, 400000):
        seqs_sz = N * 4
        markers_sz = ((N + 255) // 256) * 4
        seqs_start = tbl_start - seqs_sz - markers_sz
        if seqs_start < 0:
            continue
        markers = struct.unpack_from('<%dI' % ((N + 255) // 256), data, seqs_start)
        if markers[0] != 0:
            continue
        if any(m > 12 * 1024 * 1024 for m in markers):
            continue
        if markers[-1] < markers[0]:
            continue
        seqs = struct.unpack_from('<%dI' % N, data, seqs_start + markers_sz)
        if max(seqs) >= N:
            continue
        names_end = seqs_start
        # brute force names size
        for names_sz in range(1024, 12 * 1024 * 1024, 4):
            names_start = names_end - names_sz
            if names_start < 0:
                break
            if data[names_start] == 0 or data[names_start] > 128:
                continue
            offs_start = names_start - N * 4 - 8
            if offs_start < 0:
                continue
            base = u64(data, offs_start + N * 4)
            # arm64 kernel base: 0xffffffc0xxxxxxxx
            if not (base >> 32) == 0xffffffc0:
                continue
            if u32(data, offs_start - 4) != N:
                continue
            names = data[names_start:names_end]
            syms = decode_names(names, token_table, token_index)
            if len(syms) != N:
                return None
            offsets = struct.unpack_from('<%dI' % N, data, offs_start)
            return N, names_start, names_sz, offs_start, base, seqs_start, markers_sz, syms, offsets
    return None

def main(imgpath, outpath):
    with open(imgpath, 'rb') as f:
        data = f.read()
    cands = find_token_table(data)
    if not cands:
        print('no token table candidates')
        return 1
    print(f'{len(cands)} token table candidates')
    for tbl_size, tbl_start, idx_pos in cands[:5]:
        print(f'  tbl_start={tbl_start:#x} size={tbl_size} idx={idx_pos:#x}')
        r = try_parse(data, tbl_start, tbl_size, idx_pos)
        if r:
            N, names_start, names_sz, offs_start, base, seqs_start, markers_sz, syms, offsets = r
            print(f'PARSED: num_syms={N} names@{names_start:#x} offs@{offs_start:#x} base={base:#x}')
            addrs = {}
            for i in range(N):
                addrs[syms[i].decode(errors='replace')] = (base + offsets[i]) & 0xFFFFFFFFFFFFFFFF
            with open(outpath, 'w', encoding='utf-8', errors='replace') as f:
                for i in range(N):
                    name = syms[i].decode(errors='replace')
                    f.write(f'{addrs[name]:016x} {name}\n')
            print(f'wrote {N} symbols -> {outpath}')
            for pat in ('oplus_display0_params', 'mtk_dsi_porch', 'get_mode_enum',
                        'mtk_dsi_io_cmd', 'kallsyms_lookup_name', '_kallsyms_lookup_name',
                        'mtk_panel_ext', 'oplus_display'):
                hits = [n for n in addrs if pat in n]
                for h in hits[:12]:
                    print(f'  {h} @ {addrs[h]:#x}')
            return 0
    print('kallsyms parse failed for all candidates')
    return 1

if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2]))
