#!/usr/bin/env python3
"""List symbols of a .ko (ELF64) matching a regex, with binding/type/section.

Used to check what a *device* module really exports before we depend on it:
a kprobe can only be placed on a symbol that ends up in kallsyms, and that is
where the difference between a global (T) and a local (t) function matters.

Usage: python tools/ko_syms.py <file.ko> <regex> [--all]
"""
import re
import struct
import sys


def read(path):
    with open(path, 'rb') as f:
        return f.read()


def parse(blob):
    if blob[:4] != b'\x7fELF' or blob[4] != 2:
        raise SystemExit('not an ELF64 file')
    e_shoff, = struct.unpack_from('<Q', blob, 0x28)
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from('<HHH', blob, 0x3a)
    sh = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        name, typ, flags, addr, offset, size, link, info, align, entsize = \
            struct.unpack_from('<IIQQQQIIQQ', blob, off)
        sh.append(dict(name=name, type=typ, flags=flags, addr=addr,
                       offset=offset, size=size, link=link, info=info,
                       entsize=entsize))
    strtab_off = e_shoff + e_shstrndx * e_shentsize
    strtab = struct.unpack_from('<IIQQQQIIQQ', blob, strtab_off)[4]

    def cstr(base, off):
        end = blob.index(b'\0', base + off)
        return blob[base + off:end].decode('utf-8', 'replace')

    for s in sh:
        s['sname'] = cstr(strtab, s['name'])
    return sh, cstr


BIND = {0: 'LOCAL', 1: 'GLOBAL', 2: 'WEAK'}
TYPE = {0: 'NOTYPE', 1: 'OBJECT', 2: 'FUNC', 3: 'SECTION', 4: 'FILE'}


def main():
    path, pattern = sys.argv[1], sys.argv[2]
    want_sections = '--all' not in sys.argv
    blob = read(path)
    sections, cstr = parse(blob)
    rx = re.compile(pattern)
    hits = 0
    for s in sections:
        if s['type'] not in (2, 11):        # SYMTAB / DYNSYM
            continue
        strtab = sections[s['link']]['offset']
        n = s['size'] // 24
        for i in range(n):
            off = s['offset'] + i * 24
            name, info, other, shndx, value, size = \
                struct.unpack_from('<IBBHQQ', blob, off)
            if not name:
                continue
            nm = cstr(strtab, name)
            if not rx.search(nm):
                continue
            sec = sections[shndx]['sname'] if shndx < len(sections) else '?'
            if want_sections and sec not in ('.text', '.init.text'):
                continue
            hits += 1
            print('%-8s %-6s %-14s 0x%08x size=%-6d %s'
                  % (BIND.get(info >> 4, '?'), TYPE.get(info & 0xf, '?'),
                     sec, value, size, nm))
    if not hits:
        print('no match for %r' % pattern)


if __name__ == '__main__':
    main()
