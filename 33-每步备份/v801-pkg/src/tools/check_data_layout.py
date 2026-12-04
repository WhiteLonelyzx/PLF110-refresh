"""Disassemble layout_sections from the raw device kernel image to determine
whether struct module has a separate data_layout (i.e. whether
CONFIG_ARCH_WANTS_MODULES_DATA_IN_VMALLOC was set at build time)."""
import struct
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM

KS = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\boot-unpacked\kallsyms.kallsyms'
IMG = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\boot-unpacked\kernel.img'

syms = {}
with open(KS, encoding='utf-8', errors='replace') as f:
    for line in f:
        parts = line.split()
        if len(parts) >= 3:
            syms[parts[2]] = int(parts[0], 16)

text_va = syms.get('_text')
print('_text =', hex(text_va) if text_va else 'NOT FOUND')
for name in ('layout_sections', 'move_module', 'load_module'):
    va = syms.get(name) or syms.get('.' + name)
    print(f'{name} = {hex(va) if va else "not found"}')

data = open(IMG, 'rb').read()
md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)

target = syms.get('layout_sections')
if target and text_va:
    off = target - text_va
    print(f'file offset = {hex(off)}')
    code = data[off:off + 900]
    n = 0
    for ins in md.disasm(code, target):
        print(f'  {ins.address:#x}: {ins.mnemonic}\t{ins.op_str}')
        n += 1
        if n > 110:
            break
