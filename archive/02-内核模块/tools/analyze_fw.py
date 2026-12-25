import re, os, sys, zipfile

jar = r'C:\mtkoc\fw_analysis\oplus-services.jar'
outdir = r'C:\mtkoc\fw_analysis\dex'
os.makedirs(outdir, exist_ok=True)
z = zipfile.ZipFile(jar)
for n in z.namelist():
    if n.startswith('classes') and n.endswith('.dex'):
        z.extract(n, outdir)
z.close()

def strings(path):
    data = open(path, 'rb').read()
    # 简易 strings 提取: 长度前缀 + UTF-8
    out = set()
    i = 0
    n = len(data)
    while i < n:
        c = data[i]
        if 3 <= c <= 127:
            j = i + 1
            while j < n and j - i < c and 32 <= data[j] < 127:
                j += 1
            if j - i == c:
                try:
                    s = data[i+1:j].decode('ascii')
                    if len(s) >= 4:
                        out.add(s)
                except Exception:
                    pass
                i = j
            else:
                i += 1
        else:
            i += 1
    return out

allstr = set()
files = [f for f in os.listdir(outdir) if f.endswith('.dex')]
for f in files:
    s = strings(os.path.join(outdir, f))
    print('%s: %d strings' % (f, len(s)))
    allstr |= s

kw = ['refresh', 'RefreshRate', 'rateId', 'peak_refresh', 'frameRate', 'fps']
hits = [s for s in allstr if any(k.lower() in s.lower() for k in kw)]
print('\n=== 刷新率相关字符串 (%d) ===' % len(hits))
for s in sorted(hits)[:60]:
    print('  ', s)

print('\n=== 含 144 的字符串 ===')
for s in sorted(allstr):
    if '144' in s and len(s) < 80:
        print('  ', s)
