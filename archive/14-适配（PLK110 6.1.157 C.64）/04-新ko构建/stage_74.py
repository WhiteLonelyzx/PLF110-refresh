import io, os, re, shutil, hashlib

TREE = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\12-工作目录（原 C 盘 pt，2026-09-25）\merged\plf110_refresh'
STAGE = r'C:\plf110_rel'
DST = os.path.join(STAGE, 'plf110_refresh')

# 1) 复制到 ASCII 临时路径
if os.path.isdir(STAGE):
    shutil.rmtree(STAGE, ignore_errors=True)
shutil.copytree(TREE, DST)
n = sum(len(fs) for _, _, fs in os.walk(DST))
print('已复制模块树到 %s（%d 个文件）' % (DST, n))

# 2) 升版到 7.4
p = os.path.join(TREE, 'module.prop')
t = io.open(p, encoding='utf-8', newline='').read()
t2 = t.replace('version=7.3-Lonix', 'version=7.4-Lonix').replace('versionCode=73', 'versionCode=74')
if '双内核' not in t2:
    t2 = t2.replace('多内核版本支持：', '双内核已适配（C.60 / 6.1.134 与 C.64 / 6.1.157）。多内核版本支持：')
io.open(p, 'w', encoding='utf-8', newline='').write(t2)
io.open(os.path.join(DST, 'module.prop'), 'w', encoding='utf-8', newline='').write(t2)
print('module.prop 已升到 7.4:')
for l in t2.split('\n')[:6]:
    print('   | ' + l[:110])

# 3) 列出两颗 ko
for base, dirs, fs in os.walk(os.path.join(DST, 'ko')):
    for f in fs:
        if f.endswith('.ko'):
            p2 = os.path.join(base, f)
            print('   ko: %s  %d B  md5=%s' % (
                os.path.relpath(p2, DST), os.path.getsize(p2),
                hashlib.md5(io.open(p2, 'rb').read()).hexdigest()[:12]))
