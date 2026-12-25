import json
import struct

r = json.load(open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\master_crc.json'))
crcs = r['crcs']
for n in ['__stack_chk_guard', '__stack_chk_fail']:
    print(f'{n}: 0x{crcs[n]:08x}' if n in crcs else f'{n}: NOT in device modules')

# check the built module's text around porch_pre for a kcfi typeid preamble
KO = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\out\PLF110_144_Mode.ko'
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
    secs[shname(sh[0])] = sh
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
    if name == 'porch_pre':
        sec = secs[list(secs.keys())[st_shndx]] if False else None
        # find section by index
        sh = shdrs[st_shndx]
        file_off = sh[4] + st_value - sh[3]
        print(f'porch_pre: shndx={st_shndx} file_off=0x{file_off:x} size={st_size}')
        print('bytes BEFORE entry (-16..+16):')
        pre = data[file_off - 16:file_off + 16]
        print('  ' + ' '.join(f'{b:02x}' for b in pre))
        print('bytes AT entry (+0..32):')
        at = data[file_off:file_off + 32]
        print('  ' + ' '.join(f'{b:02x}' for b in at))
        # arm64 kcfi: 4-byte typeid immediately before function; first insn is
        # a 2x movk of the typeid into x16 then... check pattern
