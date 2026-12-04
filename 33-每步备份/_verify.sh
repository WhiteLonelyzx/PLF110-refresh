#!/bin/sh
D=/var/www/html/mods/root/plf110
echo "--- dir ---"
ls -ld "$D"
echo "--- perms ---"
find "$D" -maxdepth 2 -type f -printf '%m %s %P\n' | sort -k3
echo "--- md5 ---"
md5sum "$D"/01-必装文件*/PLF110*.zip "$D"/01-必装文件*/PLF110*.apk
echo "--- http(local) ---"
curl -sI "http://127.0.0.1/mods/root/plf110/README.txt" | head -n 4
U=$(python3 - "$D/01-必装文件（刷这两个）" <<'PY'
import os,sys,urllib.parse
dn=[f for f in os.listdir(sys.argv[1]) if f.endswith('.zip')][0]
print('/mods/root/plf110/01-必装文件（刷这两个）/'+dn)
PY
)
U2=$(python3 -c "import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1]))" "$U")
echo "url=$U2"
curl -sI "http://127.0.0.1$U2" | head -n 5
