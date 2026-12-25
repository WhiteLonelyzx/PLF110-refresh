import struct
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM

KO = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\mediatek-drm.ko'
data = open(KO, 'rb').read()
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
syms = {}
for i in range(symtab[5] // 24):
    st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', sd, i * 24)
    if not st_name or st_shndx == 0:
        continue
    e = st.find(b'\x00', st_name)
    name = st[st_name:e].decode(errors='replace')
    syms[name] = (st_shndx, st_value, st_size, st_info & 0xf)

md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)

def dump(name, maxn=400):
    if name not in syms:
        print(f'--- {name}: NOT FOUND ---')
        return
    shndx, value, size, typ = syms[name]
    if shn(shndx) != '.text':
        print(f'--- {name}: not in .text ---')
        return
    sh = shdrs[shndx]
    off = sh[4] + value - sh[3]
    ins = [(i.address, i.mnemonic, i.op_str) for i in md.disasm(data[off:off + size], 0)]
    print(f'--- {name} (size {size}, {len(ins)} insns) ---')
    for a, mn, ops in ins[:maxn]:
        if mn in ('ldr', 'blr', 'cbz', 'mov', 'ldp', 'add'):
            print(f'  {a:6d} {mn} {ops}')

for target in ('mtk_dsi_change_mode', 'mtk_dsi_mode_switch', 'mtk_dsi_set_mode'):
    dump(target, 200)
    print()
