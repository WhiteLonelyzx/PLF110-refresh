#!/system/bin/sh
echo "lines containing sfModeId: $(dumpsys display 2>/dev/null | grep -c 'sfModeId=')"
dumpsys display 2>/dev/null | grep 'sfModeId=' | head -n 2 | cut -c1-260
echo "--- awk on one line ---"
dumpsys display 2>/dev/null | grep 'sfModeId=' | head -n 1 | sed -n 's/.*sfModeId=\([0-9][0-9]*\).*/sfModeId=\1/p'
echo "--- count of fps= tokens in first line ---"
dumpsys display 2>/dev/null | grep 'sfModeId=' | head -n 1 | grep -o 'fps=[0-9.]*' | head -n 5
