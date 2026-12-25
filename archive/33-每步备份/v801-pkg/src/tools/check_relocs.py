import struct

FILES = {
    'PLF110_144_Mode.ko': r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\out\PLF110_144_Mode.ko',
    'aa600_p_3 (device)': r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_3_a0025_vdo_panel.ko',
}

RELOC_NAMES = {
    257: 'R_AARCH64_ABS64', 258: 'R_AARCH64_ABS32', 259: 'R_AARCH64_ABS16',
    260: 'R_AARCH64_PREL64', 261: 'R_AARCH64_PREL32', 262: 'R_AARCH64_PREL16',
    275: 'R_AARCH64_ADR_PREL_LO21', 276: 'R_AARCH64_ADR_PREL_PG_HI21',
    277: 'R_AARCH64_ADR_PREL_PG_HI21_NC', 278: 'R_AARCH64_ADD_ABS_LO12_NC',
    279: 'R_AARCH64_LDST8_ABS_LO12_NC', 282: 'R_AARCH64_TSTBR14',
    283: 'R_AARCH64_CONDBR19', 285: 'R_AARCH64_JUMP26', 286: 'R_AARCH64_CALL26',
    299: 'R_AARCH64_LDST16_ABS_LO12_NC', 300: 'R_AARCH64_LDST32_ABS_LO12_NC',
    301: 'R_AARCH64_LDST64_ABS_LO12_NC', 312: 'R_AARCH64_LDST128_ABS_LO12_NC',
    311: 'R_AARCH64_MOVW_UABS_G0_NC',
}

for tag, path in FILES.items():
    data = open(path, 'rb').read()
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
    print(f'===== {tag} =====')
    types = {}
    reloc_secs = 0
    for sh in shdrs:
        name = shname(sh[0])
        if sh[1] == 4:  # SHT_RELA
            reloc_secs += 1
            blob = data[sh[4]:sh[4] + sh[5]]
            for o in range(0, len(blob) - 23, 24):
                r_offset, r_info, r_addend = struct.unpack_from('<QQq', blob, o)
                t = r_info & 0xFFFFFFFF
                types[t] = types.get(t, 0) + 1
    print(f'  rela sections: {reloc_secs}, relocations: {sum(types.values())}')
    for t, n in sorted(types.items(), key=lambda x: -x[1]):
        print(f'    {RELOC_NAMES.get(t, "type " + str(t))}: {n}')
    print(f'  .plt: {"yes" if any(shname(s[0]) == ".plt" for s in shdrs) else "no"}')
    interesting = [shname(s[0]) for s in shdrs
                   if shname(s[0]).startswith(('.text', '.data', '.rodata',
                                                '.gnu.linkonce', '__versions',
                                                '.plt', '.init'))]
    print(f'  sections: {sorted(set(interesting))}')
    print()
