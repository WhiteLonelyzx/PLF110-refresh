#!/usr/bin/env python3
"""Python port of arch/arm64/tools/gen-cpucaps.awk — generates
include/generated/asm/cpucaps.h from the kernel's arch/arm64/tools/cpucaps
list. Deterministic, no awk dependency."""
import os

KERNEL = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src',
    'v163500',
    'android_kernel_oneplus_mt6989-76bcc45d34eac1a834830b356d0589020f4be059')
CPUCAPS_IN = os.path.join(KERNEL, 'arch', 'arm64', 'tools', 'cpucaps')
OUT = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'hdrs',
    'arch', 'arm64', 'include', 'generated', 'asm', 'cpucaps.h')


def main():
    caps = []
    with open(CPUCAPS_IN, encoding='utf-8', errors='replace') as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith('#'):
                continue
            caps.append(line)
    lines = []
    lines.append('#ifndef __ASM_CPUCAPS_DEFS_H')
    lines.append('#define __ASM_CPUCAPS_DEFS_H')
    lines.append('')
    lines.append('/* Generated file - do not edit */')
    lines.append('')
    lines.append(f'#define ARM64_NCAPS\t\t\t{len(caps)}')
    lines.append('')
    lines.append('enum arm64_capabilities {')
    for i, cap in enumerate(caps):
        comma = ',' if i < len(caps) - 1 else ''
        lines.append(f'\tARM64_{cap}{comma}')
    lines.append('};')
    lines.append('')
    lines.append('#endif /* __ASM_CPUCAPS_DEFS_H */')
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w') as f:
        f.write('\n'.join(lines) + '\n')
    print(f'generated {OUT} ({len(caps)} caps)')


if __name__ == '__main__':
    main()
