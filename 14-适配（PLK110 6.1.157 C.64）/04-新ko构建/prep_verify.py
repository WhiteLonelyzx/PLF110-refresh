import io, os, re, sys, json, struct

W = r'D:\PLF110-144Hz资料汇总\14-适配（PLK110 6.1.157 C.64）'
ROOT = r'C:\mtkoc'
IMG = os.path.join(W, '02-boot解包', 'Image')
SYMS = r'C:\Users\yzx20\Desktop\适配1\plf110-crc2.txt'
OUT_ALL = os.path.join(W, '03-CRC提取', 'c64-crcs-all.json')

# 1) 提取全部 CRC（15k+），供 verify_ko 完整校验
data = io.open(IMG, 'rb').read()
sym, ksymtab = {}, {}
for line in io.open(SYMS, encoding='utf-8', errors='replace'):
    p = line.split()
    if len(p) < 3: continue
    try: a = int(p[0], 16)
    except ValueError: continue
    sym[p[2]] = a
    if p[2].startswith('__ksymtab_') and '[' not in line:
        ksymtab[p[2][len('__ksymtab_'):]] = a
fi = data.find(b'Linux version 6.1.157')
delta = sym['linux_banner'] - fi
def rd32(va):
    o = va - delta
    return struct.unpack_from('<I', data, o)[0] if 0 <= o <= len(data) - 4 else None
all_crcs = {}
for tname, ks_s, ks_e, kc_s, kc_e in [('k', '__start___ksymtab', '__stop___ksymtab', '__start___kcrctab', '__stop___kcrctab'),
                                      ('g', '__start___ksymtab_gpl', '__stop___ksymtab_gpl', '__start___kcrctab_gpl', '__stop___kcrctab_gpl')]:
    ks0, ks1, kc0 = sym[ks_s], sym[ks_e], sym[kc_s]
    for name, a in ksymtab.items():
        if ks0 <= a < ks1:
            c = rd32(kc0 + ((a - ks0) // 12) * 4)
            if c is not None: all_crcs[name] = c
json.dump({'crcs': all_crcs, 'count': len(all_crcs), 'kernel': '6.1.157-android14-11-o-gc2dad16af736'},
          io.open(OUT_ALL, 'w', encoding='utf-8'), ensure_ascii=False)
print('全部 CRC 已导出: %d 条 -> %s' % (len(all_crcs), OUT_ALL))

# 2) 生成 C.64 版校验脚本（把写死的路径/vermagic 改成命令行参数）
src = io.open(os.path.join(ROOT, 'tools', 'verify_ko.py'), encoding='utf-8').read()
src2 = re.sub(r"KO = r'[^']*'", "KO = sys.argv[1]", src)
src2 = re.sub(r"MASTER = json\.load\(open\(r'[^']*'\)\)", "MASTER = json.load(open(sys.argv[2]))", src2)
src2 = re.sub(r"DEVICE_VERMAGIC = '[^']*'", "DEVICE_VERMAGIC = sys.argv[3]", src2)
vp = os.path.join(W, '04-新ko构建', 'verify_ko2.py')
io.open(vp, 'w', encoding='utf-8', newline='').write(src2)
print('已生成 ' + vp)
print('  替换检查: KO=%s MASTER=%s VERMAGIC=%s' % ('sys.argv[1]' in src2, 'sys.argv[2]' in src2, 'sys.argv[3]' in src2))
