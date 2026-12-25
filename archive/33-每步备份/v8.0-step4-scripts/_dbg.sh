MODDIR="$1/mod"
while read -r sum path; do
  [ -n "$path" ] || continue
  rel=`echo "$path" | sed "s|^\./||"`
  live="$MODDIR/$rel"
  cur=$(md5sum "$live" 2>/dev/null | cut -d" " -f1)
  if [ -f "$live" ]; then ex=yes; else ex=no; fi
  echo "path=[$path] rel=[$rel] sum=$sum cur=$cur exists=$ex"
done < "$1/state/backup/manifest.md5"
