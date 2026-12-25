import struct

for path in [r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_3_a0025_vdo_panel.ko',
             r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_7_a0025_vdo_panel.ko']:
    data = open(path, 'rb').read()
    print(path.split('\\')[-1])
    # find all AA600_A0025 occurrences
    pos = 0
    hits = []
    while True:
        i = data.find(b'AA600_A0025', pos)
        if i < 0:
            break
        hits.append(i)
        pos = i + 1
    print('  string hits:', [hex(h) for h in hits])
    # ext_params_120Hz file offset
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
    for i, sh in enumerate(shdrs):
        if shname(sh[0]) == '.symtab':
            symtab = sh
        if shname(sh[0]) == '.strtab':
            strtab = sh
    symdata = data[symtab[4]:symtab[4] + symtab[5]]
    strdata = data[strtab[4]:strtab[4] + strtab[5]]
    for i in range(symtab[5] // 24):
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
        if not st_name:
            continue
        end = strdata.find(b'\x00', st_name)
        name = strdata[st_name:end].decode(errors='replace')
        if name == 'ext_params_120Hz':
            sec = shdrs[st_shndx]
            file_off = sec[4] + st_value - sec[3]
            print(f'  ext_params_120Hz: shndx={st_shndx} value=0x{st_value:x} file_off=0x{file_off:x} size={st_size}')
            for h in hits:
                if file_off <= h < file_off + st_size:
                    print(f'    -> vendor offset inside = 0x{h - file_off:x}')
