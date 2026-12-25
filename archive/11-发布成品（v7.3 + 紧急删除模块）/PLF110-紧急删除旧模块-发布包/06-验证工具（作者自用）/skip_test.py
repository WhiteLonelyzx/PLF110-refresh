import os, io, zipfile, shutil, subprocess, hashlib

ADB = r'C:\Android\adb.exe'
KIT = r'C:\pt\test_kit'
AUTHOR = os.path.join(KIT, 'author_pack')
REPAIR = r'C:\pt\repair_mod\plf110_repair'
OCZIP = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\pt（原 C 盘工作目录，含设置APK分析与LSPosed模块工程）\oc_author.zip'
MD = '/data/adb/modules'

def run(args, t=300):
    p = subprocess.run(args, capture_output=True, timeout=t)
    return p.returncode, ((p.stdout or b'') + (p.stderr or b'')).decode('utf-8', 'replace').strip()

def root(cmd, t=300):
    assert "'" not in cmd, cmd
    return run([ADB, 'shell', "su -c '" + cmd + "'"], t)

print('=== 0) 解出原作者包并把修复包重新放回 ===')
if os.path.isdir(AUTHOR): shutil.rmtree(AUTHOR)
os.makedirs(AUTHOR, exist_ok=True)
with zipfile.ZipFile(OCZIP) as z:
    for i in z.infolist():
        if i.is_dir(): continue
        out = os.path.join(AUTHOR, i.filename.replace('/', os.sep))
        os.makedirs(os.path.dirname(out), exist_ok=True)
        io.open(out, 'wb').write(z.read(i.filename))
print('  原作者包: ' + ', '.join(sorted(os.listdir(AUTHOR))))

print('\n=== 1) 把"原作者包"装到 /data/adb/modules/plf110_144（id 与我们的旧内核模块相同）===')
root('rm -rf ' + MD + '/plf110_144')
rc, out = run([ADB, 'push', AUTHOR, MD + '/plf110_144'])
root('chmod -R 755 ' + MD + '/plf110_144')
rc, out = root('cat ' + MD + '/plf110_144/module.prop')
print('  设备上该模块的 module.prop:')
for l in out.split('\n')[:5]:
    print('    | ' + l)

print('\n=== 2) 重新放回修复包并手动执行它的 post-fs-data.sh ===')
root('rm -rf ' + MD + '/plf110_repair')
run([ADB, 'push', REPAIR, MD + '/plf110_repair'])
root('chmod -R 755 ' + MD + '/plf110_repair')
rc, out = root('sh ' + MD + '/plf110_repair/post-fs-data.sh')
print('  脚本执行返回码: %d' % rc)

print('\n=== 3) 检查结果 ===')
rc, exists = root('ls -d ' + MD + '/plf110_144 2>/dev/null || echo GONE')
kept = 'GONE' not in exists
print('  [%s] 原作者包是否被保留' % ('PASS' if kept else 'FAIL'))
rc, rep = root('tail -n 12 /data/adb/plf110_repair_report.txt')
print('  报告尾部:')
for l in rep.split('\n'):
    if l.strip():
        print('    | ' + l)
skipped = ('跳过' in rep) and ('plf110_144' in rep)
print('  [%s] 报告里明确写了"跳过"' % ('PASS' if skipped else 'FAIL'))

print('\n=== 4) 清理测试残留（删除原作者包与修复包目录）===')
root('rm -rf ' + MD + '/plf110_144 ' + MD + '/plf110_repair /data/adb/plf110_repair_report.txt')
rc, out = root('ls ' + MD)
print('  当前模块: ' + ' '.join(sorted(out.split())))
print('  测试残留已清除: %s' % ('是' if 'plf110_144' not in out and 'plf110_repair' not in out else '否'))
print('\n结论: ' + ('内容识别生效，不会误删他人模块 ✅' if kept and skipped else '存在异常，需要复查 ❌'))
