#!/usr/bin/env python3
# 为 C.64 (6.1.157) 编译一份 ko：改 CRC -> build -> 另存 -> 还原
import io, os, re, sys, json, shutil, subprocess

W = r'D:\PLF110-144Hz资料汇总\14-适配（PLK110 6.1.157 C.64）'
IMG = os.path.join(W, '02-boot解包', 'Image')
CRCS = os.path.join(W, '03-CRC提取', 'c64-crcs-35.json')
ROOT = r'C:\mtkoc'
SRC = os.path.join(ROOT, 'src', 'PLF110_144_Mode.c')
OUT = os.path.join(ROOT, 'out')
CLANG = r'C:\llvm\bin\clang.exe'
LLD = r'C:\llvm\bin\lld.exe'
PY = sys.executable

# 1) 从他镜像里取 vermagic
data = open(IMG, 'rb').read()
key = b'6.1.157-android14-11-o-gc2dad16af736'
idx = data.find(key)
vermagic = None
while idx >= 0:
    tail = data[idx:idx + 96]
    e = tail.find(b'\x00')
    s = tail[:e if e > 0 else 96].decode('utf-8', 'replace')
    if ' SMP ' in s:
        vermagic = s.strip()
        break
    idx = data.find(key, idx + 1)
print('镜像内 vermagic: %s' % (vermagic or '(未找到，用默认后缀)'))
if not vermagic:
    vermagic = '6.1.157-android14-11-o-gc2dad16af736 SMP preempt mod_unload modversions aarch64'
vm_arg = '6.1.157-android14-11-o-gc2dad16af736'
print('传给 --vermagic: %s' % vm_arg)

# 2) 备份
shutil.copy2(os.path.join(OUT, 'PLF110_144_Mode.ko'), os.path.join(OUT, 'PLF110_144_Mode.c60.ko'))
shutil.copy2(SRC, SRC + '.c60bak')
print('已备份: out/PLF110_144_Mode.c60.ko 与 src/PLF110_144_Mode.c.c60bak')

# 3) 改 CRC
crcs = json.load(io.open(CRCS, encoding='utf-8'))['crcs']
t = io.open(SRC, encoding='utf-8', newline='').read()
pat = re.compile(r'\{ 0x([0-9a-fA-F]{8}), "([^"]+)" \}')
changed = [0]; missing = []
def repl(m):
    nm = m.group(2)
    if nm not in crcs:
        missing.append(nm); return m.group(0)
    if '%08x' % crcs[nm] != m.group(1).lower():
        changed[0] += 1
    return '{ 0x%08x, "%s" }' % (crcs[nm], nm)
t2 = pat.sub(repl, t)
io.open(SRC, 'w', encoding='utf-8', newline='').write(t2)
print('____versions 改写 %d 条，缺失 %d 条 %s' % (changed[0], len(missing), ('(' + ','.join(missing) + ')') if missing else ''))
if missing:
    print('!! 有缺失，中止'); shutil.copy2(SRC + '.c60bak', SRC); sys.exit(1)

# 4) 编译
cmd = [PY, os.path.join(ROOT, 'tools', 'build_module.py'), '--clang', CLANG, '--lld', LLD, '--vermagic', vm_arg]
print('编译: ' + ' '.join(cmd[-5:]))
p = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace')
out = (p.stdout or '') + (p.stderr or '')
for line in out.splitlines()[-8:]:
    print('  | ' + line)
ko = os.path.join(OUT, 'PLF110_144_Mode.ko')
if not os.path.exists(ko):
    print('!! 编译失败'); shutil.copy2(SRC + '.c60bak', SRC); sys.exit(1)
dst = os.path.join(OUT, 'PLF110_144_Mode.c64.ko')
shutil.copy2(ko, dst)
print('生成: %s (%d 字节)' % (dst, os.path.getsize(dst)))
shutil.copy2(dst, os.path.join(W, '04-新ko构建', 'PLF110_144_Mode.c64.ko'))

# 5) 还原源码为 C.60 版本
shutil.copy2(SRC + '.c60bak', SRC)
print('源码已还原为 C.60 版本（crc 表）')
print('现在的 out/:')
for f in sorted(os.listdir(OUT)):
    if f.endswith('.ko'):
        print('   %8d  %s' % (os.path.getsize(os.path.join(OUT, f)), f))
