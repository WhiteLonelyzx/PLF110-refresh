#!/usr/bin/env python3
"""Print numeric values of named members of the mtk ddp io_cmd enum.

The enum lives in the vendor display driver header and is preprocessor-gated, so
the values are computed the way the compiler would on a build where every
OPLUS_FEATURE_DISPLAY* block is enabled (which is the case on the device -- the
module relies on DSI_SET_CRTC_AVAIL_MODES == 0x33, MIPI_HOPPING == 0x3c and
DSI_SET_PANEL_PARAMS_BY_IDX, and those all line up with this parse).

Usage: python tools/ddp_enum.py <mtk_drm_ddp_comp.h> NAME [NAME...]
"""
import re
import sys

START = re.compile(r'enum\s+mtk_ddp_io_cmd\s*\{')


def main():
    path = sys.argv[1]
    wanted = set(sys.argv[2:])
    src = open(path, encoding='utf-8', errors='replace').read()
    m = START.search(src)
    if not m:
        raise SystemExit('enum mtk_ddp_io_cmd not found')
    body = src[m.end():]
    end = body.index('};')
    body = body[:end]

    # keep conditional blocks: the device build has them all enabled
    body = re.sub(r'#\s*(if|ifdef|ifndef|else|elif|endif)[^\n]*', '', body)
    body = re.sub(r'/\*.*?\*/', '', body, flags=re.S)
    body = re.sub(r'//[^\n]*', '', body)

    val = 0
    for item in body.split(','):
        item = item.strip()
        if not item:
            continue
        if '=' in item:
            name, expr = item.split('=', 1)
            name, expr = name.strip(), expr.strip()
            try:
                val = int(expr, 0)
            except ValueError:
                raise SystemExit('cannot evaluate %r' % expr)
        else:
            name = item
        if name in wanted:
            print('%-38s = 0x%02x (%d)' % (name, val, val))
        val += 1


if __name__ == '__main__':
    main()
