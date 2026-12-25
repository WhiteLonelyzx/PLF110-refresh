#!/usr/bin/env python3
"""Python port of arch/arm64/tools/gen-sysreg.awk — generates
include/generated/asm/sysreg-defs.h from the kernel's arch/arm64/tools/sysreg
list. Deterministic, no awk dependency (Windows-friendly)."""
import os
import sys

KERNEL = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src',
    'v163500',
    'android_kernel_oneplus_mt6989-76bcc45d34eac1a834830b356d0589020f4be059')
SYSREG_IN = os.path.join(KERNEL, 'arch', 'arm64', 'tools', 'sysreg')
OUT = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'hdrs',
    'arch', 'arm64', 'include', 'generated', 'asm', 'sysreg-defs.h')


class Gen:
    def __init__(self):
        self.block = 'None'
        self.reg = None
        self.op0 = self.op1 = self.crn = self.crm = self.op2 = None
        self.res0 = 'UL(0)'
        self.res1 = 'UL(0)'
        self.next_bit = 63
        self.field = None
        self.msb = self.lsb = None
        self.out = []

    def fatal(self, nr, msg):
        raise SystemExit(f'Error at {nr}: {msg}')

    def change_block(self, nr, this, prev, new):
        if self.block != prev:
            self.fatal(nr, f'unexpected {this} (inside {self.block})')
        self.block = new

    def expect_fields(self, nr, nf, toks):
        if len(toks) != nf:
            self.fatal(nr, f'{len(toks)} fields found where {nf} expected')

    def define(self, name, val):
        self.out.append(f'#define {name:<47} {val}')

    def define_field(self, reg, field, msb, lsb):
        self.define(reg + '_' + field, f'GENMASK({msb}, {lsb})')
        self.define(reg + '_' + field + '_MASK', f'GENMASK({msb}, {lsb})')
        self.define(reg + '_' + field + '_SHIFT', str(lsb))
        self.define(reg + '_' + field + '_WIDTH', str(msb - lsb + 1))

    def parse_bitdef(self, nr, reg, field, bitdef):
        if bitdef.isdigit():
            msb, lsb = bitdef, bitdef
        elif ':' in bitdef:
            parts = bitdef.split(':')
            if len(parts) != 2:
                self.fatal(nr, f"invalid bit-range definition '{bitdef}'")
            msb, lsb = parts[0], parts[1]
        else:
            self.fatal(nr, f"invalid bit-range definition '{bitdef}'")
        if int(msb) != self.next_bit:
            self.fatal(nr, f'{reg}.{field} starts at {msb} not {self.next_bit}')
        if not (0 <= int(msb) <= 63):
            self.fatal(nr, f'{reg}.{field} invalid high bit in \'{bitdef}\'')
        if not (0 <= int(lsb) <= 63):
            self.fatal(nr, f'{reg}.{field} invalid low bit in \'{bitdef}\'')
        if int(msb) < int(lsb):
            self.fatal(nr, f'{reg}.{field} invalid bit-range \'{bitdef}\'')
        self.msb, self.lsb = int(msb), int(lsb)
        self.next_bit = self.lsb - 1

    def run(self, path):
        self.out.append('#ifndef __ASM_SYSREG_DEFS_H')
        self.out.append('#define __ASM_SYSREG_DEFS_H')
        self.out.append('')
        self.out.append('/* Generated file - do not edit */')
        self.out.append('')
        with open(path, encoding='utf-8', errors='replace') as f:
            lines = f.read().splitlines()
        for nr, line in enumerate(lines, 1):
            toks = line.split()
            if not toks or toks[0].startswith('#'):
                continue
            first = toks[0]
            if first == 'SysregFields':
                self.change_block(nr, 'SysregFields', 'None', 'SysregFields')
                self.expect_fields(nr, 2, toks)
                self.reg = toks[1]
                self.res0 = 'UL(0)'
                self.res1 = 'UL(0)'
                self.next_bit = 63
            elif first == 'EndSysregFields':
                if self.next_bit > 0:
                    self.fatal(nr, f'Unspecified bits in {self.reg}')
                self.change_block(nr, 'EndSysregFields', 'SysregFields',
                                  'None')
                self.define(self.reg + '_RES0', '(' + self.res0 + ')')
                self.define(self.reg + '_RES1', '(' + self.res1 + ')')
                self.out.append('')
                self.reg = None
                self.res0 = None
                self.res1 = None
            elif first == 'Sysreg':
                self.change_block(nr, 'Sysreg', 'None', 'Sysreg')
                self.expect_fields(nr, 7, toks)
                self.reg = toks[1]
                self.op0, self.op1 = toks[2], toks[3]
                self.crn, self.crm, self.op2 = toks[4], toks[5], toks[6]
                self.res0 = 'UL(0)'
                self.res1 = 'UL(0)'
                self.define('REG_' + self.reg,
                            f'S{self.op0}_{self.op1}_C{self.crn}_C{self.crm}_'
                            f'{self.op2}')
                self.define('SYS_' + self.reg,
                            f'sys_reg({self.op0}, {self.op1}, {self.crn}, '
                            f'{self.crm}, {self.op2})')
                self.define('SYS_' + self.reg + '_Op0', self.op0)
                self.define('SYS_' + self.reg + '_Op1', self.op1)
                self.define('SYS_' + self.reg + '_CRn', self.crn)
                self.define('SYS_' + self.reg + '_CRm', self.crm)
                self.define('SYS_' + self.reg + '_Op2', self.op2)
                self.out.append('')
                self.next_bit = 63
            elif first == 'EndSysreg':
                if self.next_bit > 0:
                    self.fatal(nr, f'Unspecified bits in {self.reg}')
                self.change_block(nr, 'EndSysreg', 'Sysreg', 'None')
                if self.res0 is not None:
                    self.define(self.reg + '_RES0', '(' + self.res0 + ')')
                if self.res1 is not None:
                    self.define(self.reg + '_RES1', '(' + self.res1 + ')')
                if self.res0 is not None or self.res1 is not None:
                    self.out.append('')
                self.reg = None
                self.res0 = None
                self.res1 = None
            elif first == 'Fields' and self.block == 'Sysreg':
                self.expect_fields(nr, 2, toks)
                if self.next_bit != 63:
                    self.fatal(nr, f'Some fields already defined for {self.reg}')
                self.out.append(f'/* For {self.reg} fields see {toks[1]} */')
                self.out.append('')
                self.next_bit = 0
                self.res0 = None
                self.res1 = None
            elif first == 'Res0' and self.block in ('Sysreg',
                                                    'SysregFields'):
                self.expect_fields(nr, 2, toks)
                self.parse_bitdef(nr, self.reg, 'RES0', toks[1])
                self.field = f'RES0_{self.msb}_{self.lsb}'
                self.res0 = (self.res0 + ' | GENMASK_ULL(' + str(self.msb) +
                             ', ' + str(self.lsb) + ')')
            elif first == 'Res1' and self.block in ('Sysreg',
                                                    'SysregFields'):
                self.expect_fields(nr, 2, toks)
                self.parse_bitdef(nr, self.reg, 'RES1', toks[1])
                self.field = f'RES1_{self.msb}_{self.lsb}'
                self.res1 = (self.res1 + ' | GENMASK_ULL(' + str(self.msb) +
                             ', ' + str(self.lsb) + ')')
            elif first == 'Field' and self.block in ('Sysreg',
                                                     'SysregFields'):
                self.expect_fields(nr, 3, toks)
                self.field = toks[2]
                self.parse_bitdef(nr, self.reg, self.field, toks[1])
                self.define_field(self.reg, self.field, self.msb, self.lsb)
                self.out.append('')
            elif first == 'Raz' and self.block in ('Sysreg',
                                                   'SysregFields'):
                self.expect_fields(nr, 2, toks)
                self.parse_bitdef(nr, self.reg, self.field, toks[1])
            elif first == 'Enum':
                self.change_block(nr, 'Enum', 'Sysreg', 'Enum')
                self.expect_fields(nr, 3, toks)
                self.field = toks[2]
                self.parse_bitdef(nr, self.reg, self.field, toks[1])
                self.define_field(self.reg, self.field, self.msb, self.lsb)
            elif first == 'EndEnum':
                self.change_block(nr, 'EndEnum', 'Enum', 'Sysreg')
                self.field = None
                self.msb = None
                self.lsb = None
                self.out.append('')
            elif first.startswith('0b') and self.block == 'Enum':
                self.expect_fields(nr, 2, toks)
                val, name = toks[0], toks[1]
                self.define(self.reg + '_' + self.field + '_' + name,
                            'UL(' + val + ')')
            else:
                self.fatal(nr, 'unhandled statement')
        self.out.append('#endif /* __ASM_SYSREG_DEFS_H */')
        return '\n'.join(self.out) + '\n'


def main():
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    gen = Gen()
    content = gen.run(SYSREG_IN)
    with open(OUT, 'w') as f:
        f.write(content)
    print(f'generated {OUT} ({len(content.splitlines())} lines)')


if __name__ == '__main__':
    main()
