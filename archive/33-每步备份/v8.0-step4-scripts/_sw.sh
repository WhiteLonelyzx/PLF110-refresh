#!/system/bin/sh
nohup sh /data/local/tmp/_watch.sh >/dev/null 2>&1 &
sleep 1
echo "watcher pid=$(pidof sh | tr " " ",")"
