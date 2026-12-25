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

def blr_sites(name, window=9):
    if name not in syms:
        print(f'{name}: not found')
        return
    shndx, value, size, typ = syms[name]
    sh = shdrs[shndx]
    off = sh[4] + value - sh[3]
    ins = [(i.address, i.mnemonic, i.op_str) for i in md.disasm(data[off:off + size], 0)]
    print(f'=== {name}: {len(ins)} insns, indirect calls ===')
    for idx, (a, mn, ops) in enumerate(ins):
        if mn != 'blr' or not ops.startswith('x'):
            continue
        reg = ops.strip()
        ctx = ins[max(0, idx - window):idx + 2]
        loads = [f'{m} {o}' for _, m, o in ctx if m in ('ldr', 'cbz', 'mov', 'add')
                 and (reg in o or 'x0' in o or 'x1' in o or 'x2' in o)]
        print(f'  -- blr {reg} at +{a}')
        for l in loads[-7:]:
            print(f'       {l}')

for n in ('mtk_dsi_timing_change', 'mtk_dsi_dump_lcm', 'mtk_dsi_doze'):
    blr_sites(n)
    print()
