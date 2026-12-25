import json
import base64
import urllib.request

BRANCH = 'android14-6.1-2025-06'
REPO = 'aosp-mirror/kernel_common'
HDR = {'User-Agent': 'dsh'}


def get(path):
    url = (f'https://api.github.com/repos/{REPO}/contents/{path}'
           f'?ref={BRANCH}')
    req = urllib.request.Request(url, headers=HDR)
    with urllib.request.urlopen(req, timeout=60) as r:
        obj = json.load(r)
    return base64.b64decode(obj['content']).decode(errors='replace')


for p in ['arch/arm64/tools/cpucaps', 'arch/arm64/kernel/cpucaps.h',
          'arch/arm64/include/asm/cpucaps.h']:
    try:
        c = get(p)
        print('=== ', p, '===')
        print(c[:1500])
        print()
    except Exception as e:
        print('FAIL', p, e)
        print()
