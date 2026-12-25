import json, base64, os, sys
import urllib.request

dst = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\tools\vte'
files = [
    "vmlinux_to_elf/__init__.py",
    "vmlinux_to_elf/core/kallsyms.py",
    "vmlinux_to_elf/core/architecture_detecter.py",
    "vmlinux_to_elf/core/elf_symbolizer.py",
    "vmlinux_to_elf/core/auto_unpack.py",
    "vmlinux_to_elf/utils/elf.py",
    "vmlinux_to_elf/utils/lz4_legacy.py",
    "vmlinux_to_elf/utils/arm64_efi.py",
    "vmlinux_to_elf/utils/pretty_print.py",
    "vmlinux_to_elf/kernel_db/database.py",
    "vmlinux_to_elf/scripts/kallsyms_finder.py",
    "vmlinux_to_elf/scripts/vmlinux_to_elf.py",
]
req = urllib.request.Request('https://api.github.com/repos/marin-m/vmlinux-to-elf/contents/', headers={'User-Agent':'dsh'})
for f in files:
    local = os.path.join(dst, f.replace('/', os.sep))
    os.makedirs(os.path.dirname(local), exist_ok=True)
    url = 'https://api.github.com/repos/marin-m/vmlinux-to-elf/contents/' + f
    try:
        req2 = urllib.request.Request(url, headers={'User-Agent':'dsh','Accept':'application/vnd.github.v3+json'})
        with urllib.request.urlopen(req2, timeout=60) as r:
            obj = json.load(r)
        if 'content' in obj:
            data = base64.b64decode(obj['content'])
            with open(local, 'wb') as out:
                out.write(data)
            print(f'{f} -> {len(data)}')
        else:
            print(f'{f} no content (dir?)')
    except Exception as e:
        print(f'{f} FAIL: {e}')
