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

def scan(name):
    """Report every 'ldr xF,[xE]' (funcs) followed by 'ldr xN,[xF,#IMM]'
    (field load) with its KCFI typeid, inside one function."""
    if name not in syms:
        print(f'{name}: not found')
        return
    shndx, value, size, typ = syms[name]
    sh = shdrs[shndx]
    off = sh[4] + value - sh[3]
    ins = [(i.address, i.mnemonic, i.op_str) for i in md.disasm(data[off:off + size], 0)]
    print(f'=== {name} ({len(ins)} insns) ===')
    for idx, (a, mn, ops) in enumerate(ins):
        if mn != 'ldr' or not ops.startswith('x') or '[' not in ops:
            continue
        try:
            inner = ops.split('[')[1].split(']')[0]
        except IndexError:
            continue
        parts = [p.strip() for p in inner.split(',')]
        if len(parts) != 2 or not parts[1].startswith('#'):
            continue
        try:
            imm = int(parts[1][1:], 0)
        except ValueError:
            continue
        # candidate: funcs->field (0x8 .. 0x400)
        if not (0x8 <= imm <= 0x400):
            continue
        # look for a KCFI typeid pattern right after
        tid = None
        for j in range(idx + 1, min(idx + 8, len(ins))):
            if ins[j][1] == 'movk' and 'lsl #16' in ins[j][2]:
                lo = None
                hi = ins[j][2].split('#')[1].split(',')[0]
                for k in range(idx + 1, j):
                    if ins[k][1] == 'movk' and 'lsl' not in ins[k][2]:
                        lo = ins[k][2].split('#')[1]
                if lo:
                    tid = (int(hi, 0) << 16) | int(lo, 0)
                break
        print(f'  +{a:6d} field@0x{imm:03x}  {ops}' +
              (f'   kcfi=0x{tid:08x}' if tid else ''))

for n in ('mtk_output_en_doze_switch', 'mtk_output_dsi_enable'):
    scan(n)
    print()
