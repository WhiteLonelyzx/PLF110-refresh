import struct
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM

KO = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\mediatek-drm.ko'

def parse_elf(path):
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
    symtab = strtab = None
    secs = {}
    for i, sh in enumerate(shdrs):
        secs[i] = {'name': shname(sh[0]), 'off': sh[4], 'size': sh[5], 'addr': sh[3]}
        if shname(sh[0]) == '.symtab':
            symtab = sh
        if shname(sh[0]) == '.strtab':
            strtab = sh
    syms = {}
    symdata = data[symtab[4]:symtab[4] + symtab[5]]
    strdata = data[strtab[4]:strtab[4] + strtab[5]]
    for i in range(symtab[5] // 24):
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
        if not st_name or st_shndx == 0:
            continue
        end = strdata.find(b'\x00', st_name)
        name = strdata[st_name:end].decode(errors='replace')
        if not name.startswith('$'):
            syms[name] = {'shndx': st_shndx, 'value': st_value, 'size': st_size}
    return data, secs, syms

data, secs, syms = parse_elf(KO)
md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)

def dump(name, n=40, filt=None):
    s = syms[name]
    sec = secs[s['shndx']]
    start = sec['off'] + s['value'] - sec['addr']
    ins = [(i.address, i.mnemonic, i.op_str) for i in md.disasm(data[start:start + s['size']], 0)]
    print(f'--- {name} (size {s["size"]}) ---')
    for off, mn, ops in ins[:n]:
        if filt and not any(f in ops for f in filt):
            continue
        print(f'  {off:5d} {mn} {ops}')
    return ins

print('== mtk_dsi_get_panel_ext: panel offset ==')
dump('mtk_dsi_get_panel_ext', 40)
print()
print('== mtk_dsi_connector_get_modes: conn offset ==')
dump('mtk_dsi_connector_get_modes', 40)
print()
print('== mtk_mipi_clk_change: d_rate offset ==')
dump('mtk_mipi_clk_change', 40)
print()
print('== mtk_dsi_connector_funcs / helper funcs (get_modes wiring) ==')
for nm in ('mtk_dsi_connector_funcs', 'mtk_dsi_conn_helper_funcs'):
    if nm in syms:
        s = syms[nm]
        print(f'  {nm}: size {s["size"]} (data section)')
