import io, os, hashlib, struct, json, sys

OUT = r'C:\mtkoc\out'
W = r'D:\PLF110-144Hz资料汇总\14-适配（PLK110 6.1.157 C.64）'

def md5(p):
    return hashlib.md5(io.open(p, 'rb').read()).hexdigest()

print('=== 两个 ko 的 md5 ===')
for f in ['PLF110_144_Mode.c60.ko', 'PLF110_144_Mode.c64.ko', 'PLF110_144_Mode.ko']:
    p = os.path.join(OUT, f)
    print('  %-34s %s  %d B' % (f, md5(p) if os.path.exists(p) else '(缺)', os.path.getsize(p) if os.path.exists(p) else 0))

def versions_of(path):
    d = io.open(path, 'rb').read()
    # 解析 ELF 节表找 __versions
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
                crc = struct.unpack_from('<I', d, off)[0]
                name = d[off + 4:off + 64].split(b'\x00')[0].decode('utf-8', 'replace')
                out[name] = crc
            return out
    return None

v60 = versions_of(os.path.join(OUT, 'PLF110_144_Mode.c60.ko'))
v64 = versions_of(os.path.join(OUT, 'PLF110_144_Mode.c64.ko'))
his = json.load(io.open(os.path.join(W, '03-CRC提取', 'c64-crcs-35.json'), encoding='utf-8'))['crcs']
print()
print('=== ko 内 __versions 表核对（前 6 条）===')
print('  %-24s %-12s %-12s %-12s' % ('符号', 'c64.ko', 'c60.ko', '他的内核'))
for k in list(his)[:6]:
    print('  %-24s 0x%08x   0x%08x   0x%08x' % (k, v64.get(k, 0), v60.get(k, 0), his[k]) if v64 and v60 else '  (解析失败)')
if v64 and v60:
    n_his = sum(1 for k in his if v64.get(k) == his[k])
    n_60 = sum(1 for k in his if v60.get(k) == his[k])
    print()
    print('  c64.ko 与他的内核 CRC 一致: %d/35' % n_his)
    print('  c60.ko 与他的内核 CRC 一致: %d/35' % n_60)
    print('  结论: ' + ('c64.ko 已经是按他内核 CRC 编译的 ✅' if n_his == 35 else 'c64.ko 还是旧表 ❌ -> 需要重新链接'))
print()
print('=== 正确的 LLD 路径检查 ===')
for p in [r'C:\llvm\bin\ld.lld.exe', r'C:\llvm\bin\lld.exe']:
    print('  %s : %s' % (p, '存在' if os.path.exists(p) else '不存在'))
