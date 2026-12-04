#!/usr/bin/env python3
"""Verify struct offsets + io_cmd enum values from mediatek-drm.ko disassembly."""
import struct, json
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
        off = e_shoff + i * e_shentsize
        shdrs.append(struct.unpack_from('<IIQQQQIIQQ', data, off))
    shstr_off = shdrs[e_shstrndx][4]
    def shname(idx):
        end = data.find(b'\x00', shstr_off + idx)
        return data[shstr_off + idx:end].decode(errors='replace')
    symtab = None
    strtab = None
    secs = {}
    for i, sh in enumerate(shdrs):
        secs[i] = {'name': shname(sh[0]), 'off': sh[4], 'size': sh[5], 'addr': sh[3]}
        if shname(sh[0]) == '.symtab':
            symtab = sh
        if shname(sh[0]) == '.strtab':
            strtab = sh
    syms = {}
    if symtab and strtab:
        symdata = data[symtab[4]:symtab[4] + symtab[5]]
        strdata = data[strtab[4]:strtab[4] + strtab[5]]
        for i in range(symtab[5] // 24):
            st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
            if not st_name or st_shndx == 0:
                continue
            end = strdata.find(b'\x00', st_name)
            name = strdata[st_name:end].decode(errors='replace')
            if name.startswith('$'):
                continue
            syms[name] = {'shndx': st_shndx, 'value': st_value, 'size': st_size}
    return data, secs, syms

def func_bytes(data, secs, sym):
    shndx = sym['shndx']
    sec = secs[shndx]
    start = sec['off'] + sym['value'] - sec['addr']
    return start, sym['size']

def disasm(data, start, size, base=0):
    md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
    md.detail = False
    code = data[start:start + size]
    insns = []
    for ins in md.disasm(code, base):
        insns.append((ins.address - base, ins.mnemonic, ins.op_str))
    return insns

data, secs, syms = parse_elf(KO)

def find_loads(insns, want_size):
    out = []
    for off, mn, ops in insns:
        if mn == 'ldr' and '#' in ops:
            # ldr x?, [x?, #imm]
            try:
                imm = int(ops.split('#')[1].split(']')[0].strip(), 0)
            except ValueError:
                continue
            if '[' in ops:
                out.append((off, imm))
    return out

print('=== _dsi_get_data_rate: ALL 8-byte ldr immediates ===')
s = syms['_dsi_get_data_rate']
start, size = func_bytes(data, secs, s)
ins = disasm(data, start, size)
for off, mn, ops in ins:
    if mn == 'ldr' and '#' in ops and '[' in ops:
        reg = ops.split(',')[0].strip()
        if reg.startswith('x'):
            try:
                imm = int(ops.split('#')[1].split(']')[0].strip(), 0)
            except (ValueError, IndexError):
                continue
            print(f'  {off:5d} ldr x imm=0x{imm:x}  {ops}')

print()
print('=== mtk_dsi_clk_change first 70 insns ===')
s = syms['mtk_dsi_clk_change']
start, size = func_bytes(data, secs, s)
ins = disasm(data, start, size)
for off, mn, ops in ins[:70]:
    print(f'  {off:5d} {mn} {ops}')

print()
print('=== mtk_dsi_clk_change: hopping_sta / data_rate / ext ===')
s = syms['mtk_dsi_clk_change']
start, size = func_bytes(data, secs, s)
ins = disasm(data, start, size)
for off, mn, ops in ins:
    if mn in ('strb', 'str', 'ldr') and '#' in ops and '[' in ops:
        try:
            imm = int(ops.split('#')[1].split(']')[0].strip(), 0)
        except (ValueError, IndexError):
            continue
        if mn == 'strb' and imm < 0x400:
            print(f'  {off:5d} {mn} imm=0x{imm:x}  {ops}')
        if mn in ('str', 'ldr') and (imm < 0x200) and ('x1' in ops or 'x19' in ops or 'x20' in ops or 'x21' in ops):
            print(f'  {off:5d} {mn} imm=0x{imm:x}  {ops}')

print()
print('=== mtk_dsi_porch_setting: container_of identity (ddp_comp@0?) ===')
s = syms['mtk_dsi_porch_setting']
start, size = func_bytes(data, secs, s)
ins = disasm(data, start, size)
for off, mn, ops in ins[:12]:
    print(f'  {off:5d} {mn} {ops}')

print()
print('=== mtk_drm_crtc_init_para: ALL mov w2,#imm + io_cmd call pattern ===')
s = syms['mtk_drm_crtc_init_para']
start, size = func_bytes(data, secs, s)
ins = disasm(data, start, size)
for i, (off, mn, ops) in enumerate(ins):
    if mn == 'mov' and ops.startswith('w2, #'):
        try:
            imm = int(ops.split('#')[1], 0)
        except ValueError:
            continue
        if imm > 20000:
            continue
        window = ins[i:i + 18]
        has_funcs = any(m == 'ldr' and '#0x70' in o for _, m, o in window)
        has_io = any(m == 'ldr' and '#0x88' in o for _, m, o in window)
        has_blr = any(m == 'blr' for _, m, o in window)
        if has_funcs and has_io and has_blr:
            print(f'  io_cmd enum candidate: {imm} (0x{imm:x}) at insn {off}')
        elif has_funcs or has_io:
            print(f'  partial io pattern imm={imm} (0x{imm:x}) funcs={has_funcs} io={has_io} blr={has_blr} at {off}')
