#!/usr/bin/env python3
"""Extract modinfo/vermagic/__versions from an arm64 .ko ELF file."""
import struct, sys, os

def parse_ko(path):
    with open(path, 'rb') as f:
        data = f.read()
    if data[:4] != b'\x7fELF':
        print('not ELF')
        return None
    ei_class = data[4]   # 1=32bit 2=64bit
    ei_data = data[5]    # 1=LE 2=BE
    assert ei_class == 2 and ei_data == 1, 'need 64-bit LE'
    endian = '<'
    # ELF64 header
    e_shoff = struct.unpack_from(endian + 'Q', data, 0x28)[0]
    e_shentsize = struct.unpack_from(endian + 'H', data, 0x3A)[0]
    e_shnum = struct.unpack_from(endian + 'H', data, 0x3C)[0]
    e_shstrndx = struct.unpack_from(endian + 'H', data, 0x3E)[0]

    shdrs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        shdrs.append(struct.unpack_from(endian + 'IIQQQQIIQQ', data, off))

    # section name string table
    shstr_off = shdrs[e_shstrndx][4]
    shstr_size = shdrs[e_shstrndx][5]
    shstr = data[shstr_off:shstr_off + shstr_size]

    def sh_name(idx):
        end = shstr.find(b'\x00', idx)
        return shstr[idx:end].decode()

    sections = {}
    for i, sh in enumerate(shdrs):
        name = sh_name(sh[0])
        sections[name] = sh

    result = {}
    # modinfo
    if '.modinfo' in sections:
        sh = sections['.modinfo']
        blob = data[sh[4]:sh[4] + sh[5]]
        modinfo = {}
        for item in blob.split(b'\x00'):
            if b'=' in item:
                k, v = item.split(b'=', 1)
                modinfo[k.decode()] = v.decode(errors='replace')
        result['modinfo'] = modinfo
    # __versions
    if '__versions' in sections:
        sh = sections['__versions']
        blob = data[sh[4]:sh[4] + sh[5]]
        # struct modversion_info { unsigned long crc; char name[MODULE_NAME_LEN(56)]; }
        versions = []
        entry_size = 8 + 56
        for off in range(0, len(blob) - entry_size + 1, entry_size):
            crc, name = struct.unpack_from(endian + 'Q56s', blob, off)
            name = name.split(b'\x00')[0].decode()
            versions.append((name, crc & 0xFFFFFFFF))
        result['versions'] = versions
    # __ksymtab for exported symbols of this module
    if '__ksymtab' in sections:
        sh = sections['__ksymtab']
        blob = data[sh[4]:sh[4] + sh[5]]
        result['ksymtab_size'] = len(blob)
    return result

if __name__ == '__main__':
    for p in sys.argv[1:]:
        print('=' * 80)
        print('FILE:', os.path.basename(p))
        r = parse_ko(p)
        if not r:
            continue
        mi = r.get('modinfo', {})
        print('vermagic:', mi.get('vermagic', '(none)'))
        print('name:', mi.get('name', '(none)'))
        for k in ('description', 'author', 'license', 'alias', 'depends'):
            if k in mi:
                print(f'{k}: {mi[k]}')
        vers = r.get('versions', [])
        print(f'__versions entries: {len(vers)}')
        for name, crc in vers:
            print(f'  {name} = 0x{crc:08x}')
