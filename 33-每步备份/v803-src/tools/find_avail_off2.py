import json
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
for sh in shdrs:
    if shname(sh[0]) == '.symtab':
        symtab = sh
    if shname(sh[0]) == '.strtab':
        strtab = sh
symdata = data[symtab[4]:symtab[4] + symtab[5]]
strdata = data[strtab[4]:strtab[4] + strtab[5]]
syms = []
for i in range(symtab[5] // 24):
    st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
    if not st_name or st_shndx == 0:
        continue
    end = strdata.find(b'\x00', st_name)
    name = strdata[st_name:end].decode(errors='replace')
    if name.startswith('$'):
        continue
    syms.append({'name': name, 'shndx': st_shndx, 'value': st_value,
                 'size': st_size, 'type': st_info & 0xf})

# small functions whose name hints at mode index handling
cands = [s for s in syms if s['type'] == 2 and 0 < s['size'] < 140 and
         ('avail' in s['name'] or 'mode_by' in s['name'] or
          'get_mode' in s['name'] or 'mode_idx' in s['name'])]
md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
for s in sorted(cands, key=lambda x: x['size'])[:8]:
    sh = shdrs[s['shndx']]
    start = sh[4] + s['value'] - sh[3]
    print(f'=== {s["name"]} (size {s["size"]}) ===')
    for ins in md.disasm(data[start:start + s['size']], 0):
        if ins.mnemonic in ('ldr', 'str', 'cmp', 'add', 'sub', 'ldp', 'stp'):
            print(f'  {ins.address:5d} {ins.mnemonic} {ins.op_str}')
