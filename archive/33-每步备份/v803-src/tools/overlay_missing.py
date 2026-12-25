#!/usr/bin/env python3
"""Fill headers missing from the OnePlus source drop with files from the
locally extracted upstream android14-6.1 tree. Only files ABSENT locally are
copied; existing (possibly vendor-patched) files are never overwritten."""
import os
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HDRS = os.path.join(ROOT, 'hdrs')
UPSTREAM = os.path.join(ROOT, 'tools', 'upstream-hdrs', 'upstream',
                        'kernel_common-android14-6.1-2025-06')

DIRS = [
    'include/linux',
    'include/drm',
    'include/uapi/linux',
    'include/uapi/drm',
    'include/uapi/asm-generic',
    'include/asm-generic',
    'include/video',
    'include/soc',
    'include/media',
    'include/trace/events',
    'arch/arm64/include/asm',
    'arch/arm64/include/uapi/asm',
    'arch/arm64/include/generated',  # normally absent upstream; skip silently
]


def main():
    total = 0
    for d in DIRS:
        src = os.path.join(UPSTREAM, d)
        if not os.path.isdir(src):
            continue
        dst = os.path.join(HDRS, d)
        os.makedirs(dst, exist_ok=True)
        n = 0
        for root, _dirs, files in os.walk(src):
            rel = os.path.relpath(root, src)
            dstdir = os.path.join(dst, rel)
            os.makedirs(dstdir, exist_ok=True)
            for f in files:
                target = os.path.join(dstdir, f)
                if os.path.exists(target):
                    continue
                shutil.copy2(os.path.join(root, f), target)
                n += 1
                total += 1
        print(f'{d}: filled {n}')
    print(f'TOTAL filled: {total}')


if __name__ == '__main__':
    main()
