import io, os, sys, json, zipfile, hashlib, shutil

W = r'D:\PLF110-144Hz资料汇总\14-适配（PLK110 6.1.157 C.64）'
TREE = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\12-工作目录（原 C 盘 pt，2026-09-25）\merged\plf110_refresh'
C64KO = r'C:\mtkoc\out\PLF110_144_Mode.c64.ko'
KMI_NEW = '6.1.157-android14-11-o-gc2dad16af736'
KMI_OLD = '6.1.134-android14-11-o-gc14497d02db'
OUTZIP = os.path.join(W, '05-交付（发给对方）', 'PLF110 刷新率四档-v7.3-合并模块（含C.60+C.64双内核）.zip')

print('源模块树: %s (%s)' % (TREE, '存在' if os.path.isdir(TREE) else '不存在'))
assert os.path.isdir(TREE), '模块树不存在'

# 1) 把 C.64 的 ko 放进模块树
d = os.path.join(TREE, 'ko', KMI_NEW)
os.makedirs(d, exist_ok=True)
shutil.copy2(C64KO, os.path.join(d, 'PLF110_144_Mode.ko'))
print('已放入 ko/%s/PLF110_144_Mode.ko (%d 字节)' % (KMI_NEW, os.path.getsize(os.path.join(d, 'PLF110_144_Mode.ko'))))

# 2) 打包
if os.path.exists(OUTZIP): os.remove(OUTZIP)
files = []
for base, dirs, fs in os.walk(TREE):
    for f in fs:
        p = os.path.join(base, f)
        files.append((os.path.relpath(p, TREE).replace(os.sep, '/'), p))
files.sort()
with zipfile.ZipFile(OUTZIP, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for rel, p in files:
        assert '\\' not in rel
        z.write(p, rel)
print()
print('=== 打包结果: %s ===' % os.path.basename(OUTZIP))
print('  %d 个条目, %d 字节' % (len(files), os.path.getsize(OUTZIP)))
for rel, p in files:
    print('    %8d  %s' % (os.path.getsize(p), rel))

# 3) 校验 zip 内两个 ko
with zipfile.ZipFile(OUTZIP) as z:
    names = z.namelist()
    for k in ['ko/%s/PLF110_144_Mode.ko' % KMI_OLD, 'ko/%s/PLF110_144_Mode.ko' % KMI_NEW]:
        print('  %s %s' % ('OK ' if k in names else '缺失', k))
    mp = z.read('module.prop').decode('utf-8', 'replace')
    print('  module.prop 版本: ' + [l for l in mp.split('\n') if l.startswith('version=')][0])

h = hashlib.sha256(io.open(OUTZIP, 'rb').read()).hexdigest()
print()
print('  SHA256: %s' % h)

# 4) 交付副本：桌面 + 适配目录
DESK = r'C:\Users\yzx20\Desktop\发给他的适配包'
os.makedirs(DESK, exist_ok=True)
shutil.copy2(OUTZIP, DESK)
print('  已复制到: %s' % DESK)

io.open(os.path.join(DESK, '校验值.txt'), 'w', encoding='utf-8', newline='').write(
    '文件: %s\n大小: %d 字节\nSHA256: %s\n\n校验: certutil -hashfile "%s" SHA256\n' % (
        os.path.basename(OUTZIP), os.path.getsize(OUTZIP), h, os.path.basename(OUTZIP)))
print('  已写校验值.txt')
