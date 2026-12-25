import os, io, zipfile, shutil, hashlib

KIT = r'C:\pt\test_kit'
for sub in ['bad\\plf110_144', 'bad\\plf110_144_unlock', 'backup_v73', 'out']:
    os.makedirs(os.path.join(KIT, sub), exist_ok=True)

# 1) 解出两个"问题模块"（字节精确保留 BOM/CRLF）
srcs = [
    (r'D:\PLF110-144Hz资料汇总\10-工作目录归档\发布包（原桌面 PLF110-144Hz发布包）\PLF110_144_Mode-144-150-165-内核模块.zip', 'bad\\plf110_144'),
    (r'D:\PLF110-144Hz资料汇总\10-工作目录归档\发布包（原桌面 PLF110-144Hz发布包）\plf110_144_unlock-v6.2-KernelSU模块.zip', 'bad\\plf110_144_unlock'),
]
print('=== 1) 解出两个旧模块（字节精确）===')
for zp, dest in srcs:
    d = os.path.join(KIT, dest)
    if os.path.isdir(d):
        shutil.rmtree(d)
    os.makedirs(d, exist_ok=True)
    with zipfile.ZipFile(zp) as z:
        for i in z.infolist():
            if i.is_dir():
                continue
            name = i.filename.replace('/', os.sep)
            out = os.path.join(d, name)
            os.makedirs(os.path.dirname(out), exist_ok=True)
            io.open(out, 'wb').write(z.read(i.filename))
    mp = os.path.join(d, 'module.prop')
    b = io.open(mp, 'rb').read()
    print('  %-22s %d 个文件   module.prop: BOM=%s CR=%d (%d B)  md5=%s' % (
        dest, len(os.listdir(d)), b[:3] == b'\xef\xbb\xbf', b.count(b'\r'), len(b),
        hashlib.md5(b).hexdigest()[:12]))

# 2) 写一个设备端小脚本（读中文文件名用，避免 adb 命令行带中文）
show = '''#!/system/bin/sh
# 设备端辅助：列出模块 + 打印修复报告（避免 adb 命令行出现中文）
MD=/data/adb/modules
echo "### 模块目录"
for d in "$MD"/*/; do
  [ -d "$d" ] || continue
  id=$(basename "$d")
  b=$(od -An -tu1 -N3 "$d/module.prop" 2>/dev/null | awk '{print $1" "$2" "$3}')
  cr=0
  [ -f "$d/module.prop" ] && cr=$(tr -d "\\r" < "$d/module.prop" | wc -c)
  echo "  $id"
done
echo "### 目标目录状态"
for id in plf110_144 plf110_144_unlock plf110_repair plf110_refresh; do
  if [ -d "$MD/$id" ]; then echo "  EXISTS   $id"; else echo "  GONE     $id"; fi
done
echo "### 修复报告"
for f in /sdcard/PLF110-修复报告.txt /data/media/0/PLF110-修复报告.txt /data/adb/plf110_repair_report.txt; do
  if [ -f "$f" ]; then
    echo "  --- $f ---"
    cat "$f"
    break
  fi
done
echo "### 模块状态（若 v7.3 在运行）"
cat /sys/module/plf110_144_mode/parameters/status 2>/dev/null || echo "  (无 144Hz 模块)"
echo "### 内核里加载的模块"
grep -c plf110 /proc/modules 2>/dev/null
'''
io.open(os.path.join(KIT, 'out\\show.sh'), 'w', encoding='utf-8', newline='\n').write(show)
print()
print('=== 2) 设备端辅助脚本 show.sh 已生成（%d 字节）===' % len(show.encode('utf-8')))
for f in ['bad\\plf110_144', 'bad\\plf110_144_unlock', 'out\\show.sh']:
    p = os.path.join(KIT, f)
    if os.path.isfile(p):
        print('  FILE %-28s %6d B' % (f, os.path.getsize(p)))
    else:
        for ff in sorted(os.listdir(p)):
            print('  DIR  %-28s -> %s (%d B)' % (f, ff, os.path.getsize(os.path.join(p, ff))))
