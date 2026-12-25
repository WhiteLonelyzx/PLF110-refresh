"""Check that the panel functions we hook by address all live in the same ELF
section as the anchor (lcm_get_modes). If they do, runtime addresses can be
derived from raw section-relative st_value deltas, which are independent of
the kernel's module layout algorithm (and therefore of the data/init question).
"""
import struct

PANELS = [
    ('p_3', r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_3_a0025_vdo_panel.ko'),
    ('p_7', r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_7_a0025_vdo_panel.ko'),
]
WANTED = ['lcm_get_modes', 'get_mode_enum', 'panel_doze_enable',
          'panel_doze_disable', 'mtk_panel_ext_param_set']

for tag, path in PANELS:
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
    sd = data[symtab[4]:symtab[4] + symtab[5]]
    st = data[strtab[4]:strtab[4] + strtab[5]]
    found = {}
    for i in range(symtab[5] // 24):
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', sd, i * 24)
        if not st_name or st_shndx == 0:
            continue
        e = st.find(b'\x00', st_name)
        name = st[st_name:e].decode(errors='replace')
        if name in WANTED and name not in found:
            found[name] = (st_shndx, st_value, st_size)
    print(f'=== {tag} ===')
    anchor = found.get('lcm_get_modes')
    print(f'  lcm_get_modes: shndx={anchor[0]} value=0x{anchor[1]:x} section={shn(anchor[0])}')
    for n in WANTED:
        if n not in found:
            print(f'  {n}: NOT FOUND')
            continue
        shndx, value, size = found[n]
        same = 'SAME SECTION' if shndx == anchor[0] else f'DIFFERENT (shndx={shndx} {shn(shndx)})'
        delta = value - anchor[1]
        print(f'  {n}: shndx={shndx} value=0x{value:x} size={size} '
              f'delta_from_anchor={delta:+#x} ({same})')
    print()
