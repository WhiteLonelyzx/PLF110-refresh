"""Read a symbol's KCFI typeid from a .ko (typeid is the 4 bytes at sym-4)."""
import struct, sys

def shdrs(data):
    e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', data, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', data, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
    out = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        out.append(struct.unpack_from('<IIQQQQIIQQ', data, off))
    return out, e_shstrndx

def secname(data, sh, strsh):
    p = strsh[4] + sh[0]
    e = data.find(b'\x00', p)
    return data[p:e].decode()

def main():
    path = sys.argv[1]
    pat = sys.argv[2] if len(sys.argv) > 2 else 'clk_change'
    data = open(path, 'rb').read()
    sh, e_shstrndx = shdrs(data)
    strsh = sh[e_shstrndx]
    # find .symtab and its strtab
    for s in sh:
        if secname(data, s, strsh) == '.symtab':
            symsh = s
            break
    strtab = sh[symsh[6]]
    strdata = data[strtab[4]:strtab[4] + strtab[5]]
    n = symsh[5] // 24
    hits = []
    for i in range(n):
        off = symsh[4] + i * 24
        nameoff, info, other, shndx, value, size = struct.unpack_from('<IBBHQQ', data, off)
        e = strdata.find(b'\x00', nameoff)
        name = strdata[nameoff:e].decode(errors='replace')
        if pat in name:
            hits.append((name, info, shndx, value, size))
    print('symbols matching %r: %d' % (pat, len(hits)))
    for name, info, shndx, value, size in hits[:40]:
        sec = secname(data, sh[shndx], strsh) if 0 < shndx < len(sh) else '?'
        tid = None
        if 0 < shndx < len(sh):
            base = sh[shndx][4]
            fo = base + value - 4
            if 0 <= fo <= len(data) - 4:
                tid = struct.unpack_from('<I', data, fo)[0]
        print('  %-40s shndx=%d(%s) value=0x%x size=%d typeid=%s'
              % (name, shndx, sec, value, size,
                 ('0x%08x' % tid) if tid is not None else 'n/a'))

if __name__ == '__main__':
    main()
