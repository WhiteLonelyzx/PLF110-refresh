import struct, sys, json

def parse_ko(path):
    with open(path, 'rb') as f:
        data = f.read()
    e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', data, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', data, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
    shdrs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        shdrs.append(struct.unpack_from('<IIQQQQIIQQ', data, off))
    shstr_off = shdrs[e_shstrndx][4]

    def shname(idx):
        end = data.find(b'\x00', shstr_off + idx)
        return data[shstr_off + idx:end].decode()

    sections = {}
    for i, sh in enumerate(shdrs):
        sections[shname(sh[0])] = sh

    result = {'versions': {}, 'exports': []}
    if '__versions' in sections:
        sh = sections['__versions']
        blob = data[sh[4]:sh[4] + sh[5]]
        for off in range(0, len(blob) - 63, 64):
            crc, name = struct.unpack_from('<Q56s', blob, off)
            name = name.split(b'\x00')[0].decode()
            result['versions'][name] = crc & 0xFFFFFFFF
    if '__ksymtab_strings' in sections:
        sh = sections['__ksymtab_strings']
        blob = data[sh[4]:sh[4] + sh[5]]
        result['exports'] = [x.decode(errors='replace') for x in blob.split(b'\x00') if x]
    # also parse .symtab for defined symbols (to find mtk_dsi_porch_setting etc)
    if '.symtab' in sections:
        sh = sections['.symtab']
        symdata = data[sh[4]:sh[4] + sh[5]]
        strsh = shdrs[sh[6]] if sh[6] < e_shnum else None
        strdata = data[strsh[4]:strsh[4] + strsh[5]] if strsh else b''
        cnt = sh[5] // 24
        result['symbols'] = {}
        for i in range(cnt):
            st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
            if st_name == 0 or st_shndx == 0:  # UND
                continue
            end = strdata.find(b'\x00', st_name)
            name = strdata[st_name:end].decode(errors='replace')
            typ = st_info & 0xf
            bind = st_info >> 4
            result['symbols'][name] = {'addr': st_value, 'size': st_size, 'type': typ, 'bind': bind, 'shndx': st_shndx}
    return result

if __name__ == '__main__':
    for p in sys.argv[1:]:
        r = parse_ko(p)
        print(f'FILE: {p.split(chr(92))[-1]}')
        print(f'versions: {len(r["versions"])}, exports: {len(r["exports"])}, symbols: {len(r.get("symbols", {}))}')
        out = {}
        out['versions'] = r['versions']
        out['exports'] = r['exports']
        out['symbols'] = r.get('symbols', {})
        with open(p + '.json', 'w') as f:
            json.dump(out, f, indent=1)
        print(f'wrote {p}.json')
