"""Find the mtk_drm_crtc.panel_params field offset from the compiled
DSI_SET_CRTC_AVAIL_MODES handler (stores m = crtc->avail_modes;
tmp = crtc->panel_params; crtc->avail_modes_num = num; crtc->avail_modes = ...;
crtc->panel_params = ...)."""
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
    syms[name] = (st_shndx, st_value, st_size)

md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)

def parse(ops):
    """return (reg, base, imm) for ldr/str with immediate offset"""
    try:
        reg = ops.split(',')[0].strip()
        inner = ops.split('[')[1].split(']')[0]
        parts = [p.strip() for p in inner.split(',')]
        if len(parts) != 2 or not parts[1].startswith('#'):
            return None
        return reg, parts[0], int(parts[1][1:], 0)
    except (IndexError, ValueError):
        return None

def scan(name):
    if name not in syms:
        print(f'{name}: not found')
        return
    shndx, value, size = syms[name]
    sh = shdrs[shndx]
    off = sh[4] + value - sh[3]
    ins = [(i.address, i.mnemonic, i.op_str) for i in md.disasm(data[off:off + size], 0)]
    print(f'=== {name} ({len(ins)} insns): str triples w/x/x with 8-byte stride ===')
    for idx, (a, mn, ops) in enumerate(ins):
        if mn != 'str':
            continue
        p0 = parse(ops)
        if not p0 or not p0[0].startswith('w'):
            continue
        for j in range(idx + 1, min(idx + 5, len(ins))):
            if ins[j][1] != 'str':
                continue
            p1 = parse(ins[j][2])
            if not p1 or not p1[0].startswith('x'):
                continue
            for k in range(j + 1, min(j + 5, len(ins))):
                if ins[k][1] != 'str':
                    continue
                p2 = parse(ins[k][2])
                if not p2 or not p2[0].startswith('x'):
                    continue
                if p0[1] != p1[1] or p1[1] != p2[1]:
                    continue
                if p1[2] == p2[2] + 8 or p2[2] == p1[2] + 8:
                    base = min(p1[2], p2[2])
                    print(f'  +{a:6d}: avail_modes_num@0x{p0[2]:x} '
                          f'avail_modes@0x{base:x} panel_params@0x{base + 8:x}')

scan('mtk_dsi_io_cmd')
