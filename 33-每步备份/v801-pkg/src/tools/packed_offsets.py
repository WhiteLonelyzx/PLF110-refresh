import struct, os, glob, json

def parse_ko(path):
    with open(path, 'rb') as f:
        data = f.read()
    if data[:4] != b'\x7fELF':
        return None
    e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', data, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', data, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
    if e_shoff == 0 or e_shoff + e_shnum * e_shentsize > len(data):
        return None
    shdrs = []
    for i in range(e_shnum):
        shdrs.append(struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + i * e_shentsize))
    shstr_off = shdrs[e_shstrndx][4]
    def shname(idx):
        end = data.find(b'\x00', shstr_off + idx)
        return data[shstr_off + idx:end].decode(errors='replace')
    symtab = strtab = None
    secs = []
    for sh in shdrs:
        n = shname(sh[0])
        secs.append({'name': n, 'off': sh[4], 'size': sh[5], 'addr': sh[3],
                     'align': sh[7], 'flags': sh[2]})
        if n == '.symtab':
            symtab = sh
        if n == '.strtab':
            strtab = sh
    if not symtab or not strtab:
        return None
    symdata = data[symtab[4]:symtab[4] + symtab[5]]
    strdata = data[strtab[4]:strtab[4] + strtab[5]]
    out = {'symbols': {}, 'layout': {}}
    for i in range(symtab[5] // 24):
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
        if not st_name:
            continue
        end = strdata.find(b'\x00', st_name)
        name = strdata[st_name:end].decode(errors='replace')
        out['symbols'][name] = {'shndx': st_shndx, 'value': st_value, 'size': st_size,
                                'bind': st_info >> 4, 'type': st_info & 0xf}
    # simulate module loader layout: iterate SHF_ALLOC sections in file order
    SHF_ALLOC = 0x2
    cur = 0
    for sh in secs:
        if sh['flags'] & SHF_ALLOC:
            cur = (cur + sh['align'] - 1) & ~(sh['align'] - 1)
            out['layout'][sh['name']] = cur
            cur += sh['size']
    return out

def packed_off(info, name):
    s = info['symbols'].get(name)
    if not s:
        return None
    sec = info['layout'].get(None)  # placeholder
    # find section by index
    for shname, base in info['layout'].items():
        pass
    # rebuild section list with names
    # layout dict keyed by section name -> packed base; need symbol's section name
    # re-parse sections ordering
    return s

def main():
    roots = [r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules']
    targets = ['get_mode_enum', 'mtk_panel_ext_param_set', 'lcm_get_modes',
               'mtk_dsi_porch_setting', 'mtk_dsi_get_panel_ext',
               'mtk_dsi_connector_detect', 'mtk_dsi_connector_get_modes',
               'mtk_dsi_clk_change', 'mtk_dsi_io_cmd', 'mtk_panel_ext_param_get',
               'panel_doze_enable', 'panel_doze_disable', 'lcm_get_modes']
    hits = {t: [] for t in targets}
    for root in roots:
        for p in glob.glob(os.path.join(root, '*.ko')):
            info = parse_ko(p)
            if not info:
                continue
            base = os.path.basename(p)
            for t in targets:
                if t in info['symbols']:
                    s = info['symbols'][t]
                    if s['shndx'] != 0:
                        hits[t].append(base)
    print('=== symbol definition collisions across 270 modules ===')
    for t in targets:
        print(f'{t}: defined in {hits[t] if hits[t] else "NONE"}')

    # packed offsets for the two panel modules
    for p in [r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_3_a0025_vdo_panel.ko',
              r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_7_a0025_vdo_panel.ko']:
        data = open(p, 'rb').read()
        e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
        e_shentsize = struct.unpack_from('<H', data, 0x3A)[0]
        e_shnum = struct.unpack_from('<H', data, 0x3C)[0]
        e_shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
        shdrs = []
        for i in range(e_shnum):
            shdrs.append(struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + i * e_shentsize))
        shstr_off = shdrs[e_shstrndx][4]
        def shname(idx):
            end = data.find(b'\x00', shstr_off + idx)
            return data[shstr_off + idx:end].decode(errors='replace')
        symtab = strtab = None
        sec_by_idx = {}
        for i, sh in enumerate(shdrs):
            sec_by_idx[i] = {'name': shname(sh[0]), 'off': sh[4], 'size': sh[5],
                             'align': sh[7], 'flags': sh[2]}
            if shname(sh[0]) == '.symtab':
                symtab = sh
            if shname(sh[0]) == '.strtab':
                strtab = sh
        symdata = data[symtab[4]:symtab[4] + symtab[5]]
        strdata = data[strtab[4]:strtab[4] + strtab[5]]
        SHF_ALLOC = 0x2
        # packed layout: order sections by file offset (index order), compute bases
        bases = {}
        cur = 0
        for i in range(e_shnum):
            sec = sec_by_idx[i]
            if sec['flags'] & SHF_ALLOC:
                cur = (cur + sec['align'] - 1) & ~(sec['align'] - 1)
                bases[i] = cur
                cur += sec['size']
        wanted = ['get_mode_enum', 'mtk_panel_ext_param_set', 'lcm_get_modes',
                  'ext_params_60Hz', 'ext_params_90Hz', 'ext_params_120Hz',
                  'ext_params_30Hz', 'disp_mode_120Hz', 'current_fps', 'mode_id',
                  'panel_doze_enable', 'mtk_panel_ext_param_get']
        print()
        print(f'=== packed offsets: {os.path.basename(p)} ===')
        for i in range(symtab[5] // 24):
            st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
            if not st_name or st_shndx == 0:
                continue
            end = strdata.find(b'\x00', st_name)
            name = strdata[st_name:end].decode(errors='replace')
            if name in wanted:
                print(f'  {name}: 0x{bases.get(st_shndx, 0) + st_value:x}')

if __name__ == '__main__':
    main()
