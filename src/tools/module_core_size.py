#!/usr/bin/env python3
"""Compute a .ko's core_layout.size the way kernel 6.1's layout_sections()
does, so it can be compared with the size field in /proc/modules.

Usage: python tools/module_core_size.py <file.ko>
"""
import struct
import sys

SHF_WRITE = 0x1
SHF_ALLOC = 0x2
SHF_EXECINSTR = 0x4
SHF_RO_AFTER_INIT = 0x200000

MASKS = [
    (SHF_EXECINSTR | SHF_ALLOC, 0),
    (SHF_ALLOC, SHF_WRITE),
    (SHF_RO_AFTER_INIT | SHF_ALLOC, 0),
    (SHF_WRITE | SHF_ALLOC, 0),
    (SHF_ALLOC, 0),
]


def main():
    path = sys.argv[1]
    with open(path, 'rb') as f:
        d = f.read()
    e_shoff = struct.unpack_from('<Q', d, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', d, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', d, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', d, 0x3E)[0]
    sh = [struct.unpack_from('<IIQQQQIIQQ', d, e_shoff + i * e_shentsize)
          for i in range(e_shnum)]
    stroff = sh[e_shstrndx][4]

    def name(i):
        p = stroff + sh[i][0]
        return d[p:d.find(b'\x00', p)].decode(errors='replace')

    print(f'{path}: {len(sh)} sections')
    total = 0
    assigned = set()
    for m, (mask0, mask1) in enumerate(MASKS):
        for i in range(1, e_shnum):
            s = sh[i]
            flags = s[2]
            if i in assigned:
                continue
            if flags & SHF_ALLOC == 0:
                assigned.add(i)
                continue
            if (flags & mask0) != mask0:
                continue
            if mask1 and (flags & mask1):
                continue
            nm = name(i)
            if m == 1 and nm.startswith('.init'):
                continue
            align = s[8] or 1
            off = (total + align - 1) // align * align
            total = off + s[5]
            assigned.add(i)
            print(f'  group{m}  {nm:<32} size={s[5]:>7} align={align:<4} '
                  f'-> off={off:#x}')
    page = (total + 4095) // 4096 * 4096
    print(f'core_layout.size = {total} ({total:#x}), page-aligned = {page}')


if __name__ == '__main__':
    main()
