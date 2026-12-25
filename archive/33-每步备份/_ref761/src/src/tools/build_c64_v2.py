import io, os, re, sys, json, shutil, struct, subprocess

W = r'D:\PLF110-144Hz资料汇总\14-适配（PLK110 6.1.157 C.64）'
CRCS = os.path.join(W, '03-CRC提取', 'c64-crcs-35.json')
ROOT = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）'
SRC = os.path.join(ROOT, 'src', 'PLF110_144_Mode.c')
OUT = os.path.join(ROOT, 'out')
CLANG = r'C:\llvm\bin\clang.exe'
LLD = r'C:\llvm\bin\ld.lld.exe'          # <- 修正：上次误用 lld.exe
PY = sys.executable
VM = '6.1.157-android14-11-o-gc2dad16af736'

def versions_of(path):
    d = io.open(path, 'rb').read()
    e_shoff = struct.unpack_from('<Q', d, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', d, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', d, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', d, 0x3E)[0]
    sh = [struct.unpack_from('<IIQQQQIIQQ', d, e_shoff + i * e_shentsize) for i in range(e_shnum)]
    base = sh[e_shstrndx][4]
    def nm(i):
        e = d.find(b'\x00', base + i)
        return d[base + i:e].decode('utf-8', 'replace')
    for s in sh:
        if nm(s[0]) == '__versions':
            out = {}
            for i in range(s[5] // 64):
                off = s[4] + i * 64
                crc = struct.unpack_from('<Q', d, off)[0] & 0xFFFFFFFF
                name = d[off + 8:off + 64].split(b'\x00')[0].decode('utf-8', 'replace')
                out[name] = crc
            return out
    return None

crcs = json.load(io.open(CRCS, encoding='utf-8'))['crcs']

# 1) 改源码 CRC
shutil.copy2(SRC, SRC + '.c60bak')
t = io.open(SRC, encoding='utf-8', newline='').read()
pat = re.compile(r'\{ 0x([0-9a-fA-F]{8}), "([^"]+)" \}')
n_ch = [0]
def repl(m):
    nm = m.group(2)
    if nm in crcs and '%08x' % crcs[nm] != m.group(1).lower():
        n_ch[0] += 1
    return '{ 0x%08x, "%s" }' % (crcs.get(nm, int(m.group(1), 16)), nm)
io.open(SRC, 'w', encoding='utf-8', newline='').write(pat.sub(repl, t))
print('源码 CRC 改写 %d 条' % n_ch[0])

# 2) 编译（正确 LLD）
p = subprocess.run([PY, os.path.join(ROOT, 'tools', 'build_module.py'), '--clang', CLANG, '--lld', LLD, '--vermagic', VM],
                   capture_output=True, text=True, encoding='utf-8', errors='replace')
out = (p.stdout or '') + (p.stderr or '')
ok_line = [l for l in out.splitlines() if l.startswith('OK:') or 'error' in l.lower()]
for l in ok_line[-6:]:
    print('  | ' + l)
ko = os.path.join(OUT, 'PLF110_144_Mode.ko')
shutil.copy2(ko, os.path.join(OUT, 'PLF110_144_Mode.c64.ko'))
shutil.copy2(ko, os.path.join(W, '04-新ko构建', 'PLF110_144_Mode.c64.ko'))
shutil.copy2(SRC + '.c60bak', SRC)   # 还原源码
print('已生成 c64.ko 并还原源码')

# 3) 核对
v60 = versions_of(os.path.join(OUT, 'PLF110_144_Mode.c60.ko'))
v64 = versions_of(os.path.join(OUT, 'PLF110_144_Mode.c64.ko'))
print()
print('=== ko 内 __versions 核对 ===')
m = sum(1 for k in crcs if v64.get(k) == crcs[k])
m60 = sum(1 for k in crcs if v60.get(k) == crcs[k])
print('  c64.ko 与他的内核一致: %d/35' % m)
print('  c60.ko 与他的内核一致: %d/35' % m60)
print('  样例:')
for k in list(crcs)[:5]:
    print('    %-24s c64=0x%08x  c60=0x%08x  his=0x%08x' % (k, v64.get(k, 0), v60.get(k, 0), crcs[k]))
print()
print('结论: ' + ('✅ c64.ko 已按他内核的 CRC 编译' if m == 35 else '❌ 仍不对'))
