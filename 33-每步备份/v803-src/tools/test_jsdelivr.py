import urllib.request
import json

HDR = {'User-Agent': 'dsh'}
# test jsdelivr file fetch
url = ('https://cdn.jsdelivr.net/gh/aosp-mirror/kernel_common@'
       'android14-6.1-2025-06/include/linux/page.h')
try:
    req = urllib.request.Request(url, headers=HDR)
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read()
    print('page.h OK:', len(data), 'bytes')
    print(data[:120])
except Exception as e:
    print('page.h FAIL:', e)

# test jsdelivr data api listing
url2 = ('https://data.jsdelivr.com/v1/packages/gh/aosp-mirror/kernel_common'
        '@android14-6.1-2025-06?structure=flat')
try:
    req2 = urllib.request.Request(url2, headers=HDR)
    with urllib.request.urlopen(req2, timeout=90) as r:
        obj = json.load(r)
    files = obj.get('files', [])
    print('data api files:', len(files))
    if files:
        print('sample:', files[0].get('name'), files[0].get('type'))
except Exception as e:
    print('data api FAIL:', e)
