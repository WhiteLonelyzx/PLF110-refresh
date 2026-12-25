"""Verify the module's panel-funcs assumptions directly against the device's
panel .ko relocation tables.

The panel's `ext_funcs` (struct mtk_panel_funcs) and `lcm_drm_funcs`
(struct drm_panel_funcs) tables are data with RELA relocations, so the
relocation targets tell us - statically and exactly - which function pointer
lives at which struct offset.  This validates:
  * ext_funcs + 0x40        == mtk_panel_ext_param_set
  * ext_funcs + <doze offsets> == panel_doze_enable / panel_doze_disable
  * lcm_drm_funcs + <get_modes offset> == lcm_get_modes  (the anchor)
"""
import struct

PANELS = [
    ('p_3', r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_3_a0025_vdo_panel.ko'),
    ('p_7', r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_7_a0025_vdo_panel.ko'),
]
TABLES = ('ext_funcs', 'lcm_drm_funcs')


def parse(path):
    data = open(path, 'rb').read()
    e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', data, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', data, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
    shdrs = [struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + i * e_shentsize)
             for i in range(e_shnum)]
    shstr = shdrs[e_shstrndx][4]

    def shn(i):
        e = data.find(b'\x00', shstr + i)
        return data[shstr + i:e].decode(errors='replace')

    symtab = strtab = None
    for sh in shdrs:
        if shn(sh[0]) == '.symtab':
            symtab = sh
        if shn(sh[0]) == '.strtab':
            strtab = sh
    symdata = data[symtab[4]:symtab[4] + symtab[5]]
    strdata = data[strtab[4]:strtab[4] + strtab[5]]

    syms = []          # index -> dict
    for i in range(symtab[5] // 24):
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
        name = ''
        if st_name:
            e = strdata.find(b'\x00', st_name)
            name = strdata[st_name:e].decode(errors='replace')
        syms.append({'name': name, 'shndx': st_shndx, 'value': st_value,
                     'size': st_size})
    return data, shdrs, shn, syms


def main():
    for tag, path in PANELS:
        data, shdrs, shn, syms = parse(path)
        print(f'===== {tag} =====')
        by_name = {}
        for idx, s in enumerate(syms):
            if s['name'] in TABLES:
                by_name[s['name']] = (idx, s)
        for table in TABLES:
            if table not in by_name:
                print(f'  {table}: symbol not found')
                continue
            tidx, tsym = by_name[table]
            tsec = tsym['shndx']
            t_off_in_sec = tsym['value']
            print(f'  {table}: shndx={tsec} ({shn(tsec)}) off=0x{t_off_in_sec:x} '
                  f'size={tsym["size"]}')
            # find the RELA section whose sh_info == tsec
            # build a per-section symbol map for resolving addend targets
            funcs_by_sec = {}
            for s in syms:
                if s['shndx'] and s['name'] and (s['size'] or s['value']):
                    funcs_by_sec.setdefault(s['shndx'], []).append(s)
            for k in funcs_by_sec:
                funcs_by_sec[k].sort(key=lambda x: x['value'])

            def resolve(shndx, addr):
                cands = funcs_by_sec.get(shndx, [])
                best = None
                for s in cands:
                    if s['value'] <= addr and (best is None or
                                               s['value'] > best['value']):
                        best = s
                return best['name'] if best else '?'

            entries = []
            for sh in shdrs:
                if sh[1] != 4:      # SHT_RELA
                    continue
                if sh[7] != tsec:   # sh_info = target section index
                    continue
                blob = data[sh[4]:sh[4] + sh[5]]
                for o in range(0, len(blob) - 23, 24):
                    r_offset, r_info, r_addend = struct.unpack_from('<QQq', blob, o)
                    sym_idx = r_info >> 32
                    r_type = r_info & 0xFFFFFFFF
                    if not (t_off_in_sec <= r_offset < t_off_in_sec + tsym['size']):
                        continue
                    target = syms[sym_idx] if sym_idx < len(syms) else None
                    if target and target['name'] and target['shndx']:
                        name = target['name']
                    elif target and target['shndx']:
                        name = resolve(target['shndx'], r_addend)
                    else:
                        name = '?'
                    entries.append((r_offset - t_off_in_sec, r_type, name))
            entries.sort()
            for off, rtype, name in entries:
                mark = ''
                if table == 'ext_funcs' and off == 0x40:
                    mark = '   <== module uses this as ext_param_set'
                if 'doze' in name:
                    mark = '   <== AOD hook offset'
                if 'get_modes' in name or name == 'lcm_get_modes':
                    mark = '   <== anchor'
                print(f'    +0x{off:03x} type={rtype:3d} -> {name}{mark}')
        print()


if __name__ == '__main__':
    main()
