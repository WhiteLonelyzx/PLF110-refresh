import os, re
outdir = r'C:\mtkoc\fw_analysis\dex'
allstr = set()
def strings(path):
    data = open(path, 'rb').read()
    out = set(); i = 0; n = len(data)
    while i < n:
        c = data[i]
        if 3 <= c <= 127:
            j = i + 1
            while j < n and j - i < c and 32 <= data[j] < 127:
                j += 1
            if j - i == c:
                try:
                    s = data[i+1:j].decode('ascii')
                    if len(s) >= 4: out.add(s)
                except Exception: pass
                i = j
            else: i += 1
        else: i += 1
    return out
for f in os.listdir(outdir):
    if f.endswith('.dex'):
        allstr |= strings(os.path.join(outdir, f))

print('=== 含 144 且与刷新率相关 ===')
for s in sorted(allstr):
    ls = s.lower()
    if '144' in s and any(k in ls for k in ['hz','fps','refresh','rate','pulse']):
        print('  ', s)

print()
print('=== 以 persist./ro./sys. 开头且含 display/refresh/fps 的属性 ===')
for s in sorted(allstr):
    if re.match(r'^(persist|ro|sys|debug)\.', s) and any(k in s.lower() for k in ['display','refresh','fps','rate']):
        print('  ', s)

print()
print('=== 相关设置键 ===')
for s in sorted(allstr):
    if 'refresh' in s.lower() and len(s) < 60 and ('key' in s.lower() or 'settings' in s.lower() or '_' in s):
        print('  ', s)
