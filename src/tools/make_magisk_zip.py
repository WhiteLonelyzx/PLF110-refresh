#!/usr/bin/env python3
"""Package the Magisk/KernelSU module zip correctly:
 - module.prop at the ZIP ROOT (no extra folder level)
 - forward-slash entry names, LF line endings for shell scripts
 - 0755 for *.sh, 0644 for the rest

Built from the repository template (magisk-module/plf110_144) plus the freshly
built out/PLF110_144_Mode.ko, so the zip can never ship a stale driver.

Usage: python tools/make_magisk_zip.py
"""
import os
import shutil
import stat
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'magisk-module', 'plf110_144')
KO = os.path.join(ROOT, 'out', 'PLF110_144_Mode.ko')
OUT = os.path.join(ROOT, 'out', 'plf110_144_magisk.zip')

DESKTOP = r'D:\PLF110-144Hz资料汇总\15-机友适配记录\发给他的适配包'
FILES = ['module.prop', 'post-fs-data.sh', 'service.sh', 'action.sh',
         'PLF110_144_Mode.ko']


def build():
    if not os.path.isfile(KO):
        raise SystemExit(f'missing {KO} (build first)')
    if os.path.exists(OUT):
        os.remove(OUT)

    payload = {}
    for name in FILES:
        path = KO if name.endswith('.ko') else os.path.join(SRC, name)
        if not os.path.isfile(path):
            raise SystemExit(f'missing {path}')
        with open(path, 'rb') as f:
            data = f.read()
        if name.endswith('.sh'):
            data = data.replace(b'\r\n', b'\n')   # Magisk needs LF
        payload[name] = data

    with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED) as z:
        for name in FILES:
            zi = zipfile.ZipInfo(name)
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = ((0o755 if name.endswith('.sh') else 0o644)
                                | stat.S_IFREG) << 16
            z.writestr(zi, payload[name])

    print(f'{OUT}  ({os.path.getsize(OUT)} bytes)')
    with zipfile.ZipFile(OUT) as z:
        for i in z.infolist():
            mode = (i.external_attr >> 16) & 0o777
            crlf = b'\r\n' in z.read(i.filename)
            print(f'  {i.filename:24} {i.file_size:>8} bytes  mode={mode:o}'
                  f'  crlf={"YES(bad)" if crlf else "no"}')

    if os.path.isdir(DESKTOP):
        parent = os.path.dirname(DESKTOP)
        shutil.copy2(OUT, os.path.join(DESKTOP, 'plf110_144_magisk.zip'))
        shutil.copy2(KO, os.path.join(DESKTOP, 'PLF110_144_Mode.ko'))
        shutil.copy2(OUT, os.path.join(parent, 'plf110_144_magisk.zip'))
        shutil.copy2(KO, os.path.join(parent, 'PLF110_144_Mode.ko'))
        tpl = os.path.join(DESKTOP, 'magisk模块模板', 'plf110_144')
        if os.path.isdir(tpl):
            for name in FILES:
                with open(os.path.join(tpl, name), 'wb') as f:
                    f.write(payload[name])
        print('desktop package refreshed')
    else:
        print('desktop package not found; skipped')


if __name__ == '__main__':
    build()
