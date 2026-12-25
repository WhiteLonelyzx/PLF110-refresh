import io, os, struct

OUT = r'C:\mtkoc\out'
p = os.path.join(OUT, 'PLF110_144_Mode.c60.ko')
d = io.open(p, 'rb').read()
e_shoff = struct.unpack_from('<Q', d, 0x28)[0]
e_shentsize = struct.unpack_from('<H', d, 0x3A)[0]
e_shnum = struct.unpack_from('<H', d, 0x3C)[0]
e_shstrndx = struct.unpack_from('<H', d, 0x3E)[0]
sh = [struct.unpack_from('<IIQQQQIIQQ', d, e_shoff + i * e_shentsize) for i in range(e_shnum)]
base = sh[e_shstrndx][4]
def nm(i):
    e = d.find(b'\x00', base + i)
    return d[base + i:e].decode('utf-8', 'replace')
for i, s in enumerate(sh):
    if nm(s[0]) == '__versions':
        print('__versions: offset=0x%x size=%d entsize=%d flags=0x%x' % (s[4], s[5], s[9], s[2]))
        raw = d[s[4]:s[4] + 32]
        print('  前 32 字节: ' + raw.hex(' '))
        print('  解释:')
        print('    按 u64 CRCs + name@8 : crc=0x%016x name=%r' % (
            struct.unpack_from('<Q', raw, 0)[0], raw[8:32].split(b'\x00')[0]))
        print('    按 u32 CRCs + name@4 : crc=0x%08x name=%r' % (
            struct.unpack_from('<I', raw, 0)[0], raw[4:32].split(b'\x00')[0]))
        break
