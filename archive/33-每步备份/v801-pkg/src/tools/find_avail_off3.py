import struct
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM

KO = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\mediatek-drm.ko'
data = open(KO, 'rb').read()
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
symdata = data[symtab[4]:symtab[4] + symtab[5]]
strdata = data[strtab[4]:strtab[4] + strtab[5]]
target = None
for i in range(symtab[5] // 24):
    st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
    if not st_name or st_shndx == 0:
        continue
    end = strdata.find(b'\x00', st_name)
    name = strdata[st_name:end].decode(errors='replace')
    if name == 'mtk_dsi_io_cmd':
        target = (st_shndx, st_value, st_size)
        break

shndx, value, size = target
sh = shdrs[shndx]
start = sh[4] + value - sh[3]
md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
ins = [(i.address, i.mnemonic, i.op_str) for i in md.disasm(data[start:start + size], 0)]

# find a triple: str wN,[xR,#A] ; str xM,[xR,#A+8] ; str xP,[xR,#A+16]
def imm_of(ops):
    if '#' not in ops:
        return None
    try:
        return int(ops.split('#')[1].split(']')[0].strip(), 0)
    except (ValueError, IndexError):
        return None

def base_of(ops):
    try:
        return ops.split('[')[1].split(',')[0].strip()
    except IndexError:
        return None

for i in range(len(ins) - 2):
    _, m0, o0 = ins[i]
    _, m1, o1 = ins[i + 1]
    _, m2, o2 = ins[i + 2]
    if m0 != 'str' or m1 != 'str' or m2 != 'str':
        continue
    if not o0.startswith('w') or not o1.startswith('x') or not o2.startswith('x'):
        continue
    a0, a1, a2 = imm_of(o0), imm_of(o1), imm_of(o2)
    if a0 is None or a1 is None or a2 is None:
        continue
    b0, b1, b2 = base_of(o0), base_of(o1), base_of(o2)
    if b0 != b1 or b1 != b2:
        continue
    if a1 == a0 + 8 and a2 == a0 + 16:
        print(f'candidate triple at insn {ins[i][0]}: '
              f'num@{a0:#x} modes@{a1:#x} panel_params@{a2:#x} base={b0}')
