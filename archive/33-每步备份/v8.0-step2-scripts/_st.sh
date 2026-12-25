#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "hi_enable=$(cat $P/hi_enable 2>/dev/null)"
grep -o 'verified=[0-9]*' $P/status | head -1
grep -o 'active_fps=[0-9-]*' $P/status | head -1
grep -o 'avail=[0-9]*' $P/status | head -1
grep -o 'link=[0-9]*' $P/status | head -1
grep -o 'hopping=[0-9]*' $P/status | head -1
echo '--- diag hi ---'
grep -E '^(hi:|hi modes:|active table)' $P/diag
echo '--- connector modes ---'
sed -n '/^connector modes:/,/^trace:/p' $P/diag | grep '^  \['
echo '--- SurfaceFlinger mode ids ---'
dumpsys display 2>/dev/null | tr '}' '\n' | grep DisplayModeRecord | sed -n 's/.*sfModeId=\([0-9][0-9]*\).*fps=\([0-9.]*\),.*/  sfModeId \1 -> \2 Hz/p'
