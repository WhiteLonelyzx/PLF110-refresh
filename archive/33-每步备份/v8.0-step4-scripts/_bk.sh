#!/system/bin/sh
S=/data/adb/plf110_refresh
echo "manifest 行数: $(wc -l < $S/backup/manifest.md5)"
echo "含反斜杠的行数: $(grep -c "\\" $S/backup/manifest.md5 2>/dev/null)"
echo "前 3 行:"
head -n 3 $S/backup/manifest.md5
echo "backup/ko 结构:"
ls $S/backup/ko 2>/dev/null
