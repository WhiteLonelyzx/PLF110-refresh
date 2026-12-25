#!/usr/bin/env python3
"""Cross-platform build driver for PLF110_144_Mode.ko.

Works on Windows (LLVM 17.0.2 win64) or Linux/WSL2 (any clang 17 + ld.lld).
No kernel build system needed: standalone clang + lld, exact device ABI.

Usage:
    python tools/build_module.py            # auto-detect toolchain
    python tools/build_module.py --clang PATH --lld PATH
"""
import argparse
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'src', 'PLF110_144_Mode.c')
OFFSETS_GEN = os.path.join(ROOT, 'tools', 'emit_panel_offsets.py')
OFFSETS_H = os.path.join(ROOT, 'src', 'plf110_panel_offsets.h')
HDRS = os.path.join(ROOT, 'hdrs')
KERNEL = os.path.join(
    ROOT, 'src', 'v163500',
    'android_kernel_oneplus_mt6989-76bcc45d34eac1a834830b356d0589020f4be059')
MODULE_LDS_SRC = os.path.join(KERNEL, 'scripts', 'module.lds.S')
OUT = os.path.join(ROOT, 'out')
OBJ = os.path.join(OUT, 'plf110_144_mode.o')
KO = os.path.join(OUT, 'PLF110_144_Mode.ko')
LDS = os.path.join(OUT, 'module.lds')

MODULE_NAME = 'plf110_144_mode'

CFLAGS_COMMON = [
    '--target=aarch64-linux-gnu',
    '-std=gnu11', '-O2',
    '-D__KERNEL__', '-DMODULE',
    f'-DKBUILD_MODNAME="{MODULE_NAME}"',
    f'-DKBUILD_BASENAME="{MODULE_NAME}"',
    '-include', os.path.join(HDRS, 'include', 'linux', 'compiler-version.h'),
    '-include', os.path.join(HDRS, 'include', 'linux', 'kconfig.h'),
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include'),
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include', 'generated'),
    '-I', os.path.join(HDRS, 'include'),
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include', 'uapi'),
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include', 'generated', 'uapi'),
    '-I', os.path.join(HDRS, 'include', 'uapi'),
    '-I', os.path.join(HDRS, 'include', 'generated', 'uapi'),
    '-fno-pic', '-fno-PIE', '-fno-common', '-fno-builtin',
    '-fstack-protector-strong',
    # arm64 6.1 uses a per-task stack canary reached through sp_el0
    # (offsetof(struct task_struct, stack_canary) == 1592 on this kernel,
    # verified by disassembling the device's own mediatek-drm.ko: 848
    # `mrs xN, sp_el0; ldr xM, [xN, #0x638]` sequences). This makes the module
    # import __stack_chk_fail only, exactly like the stock modules.
    '-mstack-protector-guard=sysreg',
    '-mstack-protector-guard-reg=sp_el0',
    '-mstack-protector-guard-offset=1592',
    '-fno-asynchronous-unwind-tables', '-fno-unwind-tables',
    '-fno-delete-null-pointer-checks', '-fno-strict-overflow',
    '-fno-optimize-sibling-calls', '-fno-omit-frame-pointer',
    '-ffixed-x18',
    '-fsanitize=kcfi',
    '-mbranch-protection=pac-ret',
    '-mgeneral-regs-only', '-mstrict-align',
    '-mno-outline-atomics', '-mcmodel=large',
]

LDS_INCLUDES = [
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include'),
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include', 'generated'),
    '-I', os.path.join(HDRS, 'include'),
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include', 'uapi'),
    '-I', os.path.join(HDRS, 'arch', 'arm64', 'include', 'generated', 'uapi'),
    '-I', os.path.join(HDRS, 'include', 'uapi'),
    '-I', os.path.join(HDRS, 'include', 'generated', 'uapi'),
]


def find_toolchain():
    """Locate clang 17 and ld.lld."""
    candidates_clang = []
    candidates_lld = []

    # explicit env
    if os.environ.get('PLF110_CLANG'):
        candidates_clang.append(os.environ['PLF110_CLANG'])
    if os.environ.get('PLF110_LD_LLD'):
        candidates_lld.append(os.environ['PLF110_LD_LLD'])

    # Windows: LLVM 17.0.2 (extracted installer or default locations)
    for base in [
        os.path.join(ROOT, 'tools', 'llvm17', 'extracted', 'bin'),
        os.path.join(ROOT, 'tools', 'llvm17', 'bin'),
        r'C:\Program Files\LLVM\bin',
        os.path.expandvars(r'%LOCALAPPDATA%\Programs\LLVM\bin'),
    ]:
        candidates_clang.append(os.path.join(base, 'clang.exe'))
        candidates_lld.append(os.path.join(base, 'ld.lld.exe'))
        candidates_lld.append(os.path.join(base, 'lld-link.exe'))

    # Linux / WSL2
    for base in ['/usr/bin', '/usr/local/bin']:
        candidates_clang.append(os.path.join(base, 'clang'))
        candidates_lld.append(os.path.join(base, 'ld.lld'))

    clang = next((c for c in candidates_clang if os.path.isfile(c)), None)
    lld = next((c for c in candidates_lld if os.path.isfile(c)), None)

    # bare names on PATH
    if not clang:
        clang = shutil_which('clang')
    if not lld:
        lld = shutil_which('ld.lld') or shutil_which('lld')

    return clang, lld


def shutil_which(name):
    import shutil as _sh
    return _sh.which(name)


def run(cmd):
    print('+', ' '.join(cmd))
    return subprocess.run(cmd, check=False).returncode


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--clang')
    ap.add_argument('--lld')
    ap.add_argument('--vermagic', default=None,
                    help='覆盖 vermagic：为其它固件编译时传该固件的 uname -r，'
                         '例如 6.1.134-android14-11-o-gxxxxxxx（模块会自动补上 '
                         'SMP preempt mod_unload modversions aarch64）')
    args = ap.parse_args()

    os.makedirs(OUT, exist_ok=True)

    # regenerate panel offsets header (cheap, keeps everything in sync)
    print('=== generate panel offsets ===')
    if run([sys.executable, OFFSETS_GEN]):
        print('offsets generation failed')
        return 1

    clang = args.clang or None
    lld = args.lld or None
    if not clang or not lld:
        auto_clang, auto_lld = find_toolchain()
        clang = clang or auto_clang
        lld = lld or auto_lld
    if not clang or not lld:
        print('ERROR: clang 17 + ld.lld not found. Install LLVM 17.0.2 or '
              'pass --clang/--lld (or set PLF110_CLANG / PLF110_LD_LLD).')
        return 1
    print(f'clang: {clang}')
    print(f'ld.lld: {lld}')

    ver = subprocess.run([clang, '--version'], capture_output=True,
                         text=True).stdout.splitlines()
    print(ver[0] if ver else '?')
    if 'clang version 17' not in (ver[0] if ver else ''):
        print('WARNING: expected clang 17.x (KCFI hash compatibility). '
              'Continue only if you know what you are doing.')

    if not os.path.isdir(HDRS):
        print('ERROR: headers not prepared; run tools/prepare_headers.py '
              'first.')
        return 1

    # 1. module linker script from the exact kernel tree
    print('=== generate module.lds ===')
    cmd = [clang, '--target=aarch64-linux-gnu', '-E', '-P',
           '-x', 'assembler-with-cpp', '-D__KERNEL__', '-D__ASSEMBLY__',
           '-include', os.path.join(HDRS, 'include', 'linux',
                                    'compiler-version.h'),
           '-include', os.path.join(HDRS, 'include', 'linux', 'kconfig.h')]
    cmd += LDS_INCLUDES
    cmd += [MODULE_LDS_SRC, '-o', LDS]
    if run(cmd):
        print('module.lds generation failed')
        return 1

    # 2. compile
    print('=== compile ===')
    extra = []
    if args.vermagic:
        vm = args.vermagic.strip()
        if 'SMP' not in vm:
            vm = vm + ' SMP preempt mod_unload modversions aarch64'
        extra.append('-DPLF110_VERMAGIC="%s"' % vm)
        print('    vermagic override: %s' % vm)
    cmd = [clang] + CFLAGS_COMMON + extra + ['-c', SRC, '-o', OBJ]
    if run(cmd):
        print('compile failed')
        return 1

    # 3. link
    print('=== link ===')
    cmd = [lld, '-r', '-m', 'aarch64elf', '-z', 'noexecstack',
           '--build-id=sha1', '-T', LDS, '-o', KO, OBJ]
    if run(cmd):
        print('link failed')
        return 1

    size = os.path.getsize(KO)
    print(f'OK: {KO} ({size} bytes)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
