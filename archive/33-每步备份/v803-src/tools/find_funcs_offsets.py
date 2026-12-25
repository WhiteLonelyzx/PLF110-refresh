"""Extract struct mtk_panel_funcs field offsets as used by the compiled
mediatek-drm.ko: find call sites of the form

    ldr  xE, [xS, #0x910]      ; ext = dsi->ext
    ldr  xF, [xE]              ; funcs = ext->funcs      (offset 0)
    ...
    ldr  xN, [xF, #IMM]        ; fn = funcs->FIELD
    cbz  xN, ...
    ...
    blr  xN

and report IMM together with how many arguments were set up (arity), which
disambiguates ext_param_set(panel, conn, idx) from doze_enable(panel, dsi, cb, handle)
etc."""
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
funcs = {}
for i in range(symtab[5] // 24):
    st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
    if not st_name or st_shndx == 0:
        continue
    end = strdata.find(b'\x00', st_name)
    name = strdata[st_name:end].decode(errors='replace')
    if (st_info & 0xf) == 2 and st_size and not name.startswith('$'):
        sh = shdrs[st_shndx]
        if shname(st_shndx) == '.text':
            funcs[name] = (sh[4] + st_value - sh[3], st_size)

md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
results = {}
for name, (off, size) in funcs.items():
    if size > 60000:
        continue
    code = data[off:off + size]
    ins = [(i.address, i.mnemonic, i.op_str) for i in md.disasm(code, 0)]
    for idx, (a, mn, ops) in enumerate(ins):
        # ldr xE, [xS, #0x910]
        if mn != 'ldr' or '#0x910' not in ops:
            continue
        dst = ops.split(',')[0].strip()
        for j in range(idx + 1, min(idx + 10, len(ins))):
            m2, o2 = ins[j][1], ins[j][2]
            # ldr xF, [dst]   (funcs = ext->funcs)
            if m2 == 'ldr' and o2.startswith('x') and o2.split(',')[1].strip() == f'[{dst}]':
                freg = o2.split(',')[0].strip()
                for k in range(j + 1, min(j + 14, len(ins))):
                    m3, o3 = ins[k][1], ins[k][2]
                    if m3 == 'ldr' and o3.startswith('x') and f'[{freg}, #' in o3:
                        try:
                            imm = int(o3.split('#')[1].split(']')[0], 0)
                        except (ValueError, IndexError):
                            continue
                        if imm < 0x20 or imm > 0x400:
                            continue
                        # count argument setup + find blr
                        nargs = 0
                        blr = False
                        for l in range(k + 1, min(k + 16, len(ins))):
                            ml, ol = ins[l][1], ins[l][2]
                            if ml == 'blr' and ol.strip() == o3.split(',')[0].strip():
                                blr = True
                                break
                            if ml == 'mov' and ol.startswith(('x0,', 'x1,', 'x2,', 'x3,')):
                                nargs += 1
                        if blr:
                            key = (imm, nargs)
                            results.setdefault(key, []).append(name)
for key in sorted(results):
    imm, nargs = key
    names = sorted(set(results[key]))
    print(f'funcs+0x{imm:03x}  args~{nargs}  callers: {names[:6]}')
