import json
import os
import sys
import urllib.request

BASE = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\tools\upstream-hdrs'
REPO = 'aosp-mirror/kernel_common'
BRANCH = 'android14-6.1-lts'
DIRS = [
    'include/asm-generic',
    'include/uapi/asm-generic',
    'arch/arm64/include/asm',
    'arch/arm64/include/uapi/asm',
]

HDR = {'User-Agent': 'dsh'}


def get_tree(path):
    url = (f'https://api.github.com/repos/{REPO}/git/trees/{BRANCH}'
           f'?recursive=1')
    req = urllib.request.Request(url, headers=HDR)
    with urllib.request.urlopen(req, timeout=60) as r:
        obj = json.load(r)
    return obj.get('tree', [])


def download(path, dest):
    url = f'https://cdn.jsdelivr.net/gh/{REPO}@{BRANCH}/{path}'
    req = urllib.request.Request(url, headers=HDR)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
    except Exception:
        # fallback to github api contents (base64)
        url2 = f'https://api.github.com/repos/{REPO}/contents/{path}?ref={BRANCH}'
        req2 = urllib.request.Request(url2, headers=HDR)
        with urllib.request.urlopen(req2, timeout=60) as r2:
            obj = json.load(r2)
        import base64
        data = base64.b64decode(obj['content'])
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with open(dest, 'wb') as f:
        f.write(data)
    return True


def main():
    tree = get_tree(BRANCH)
    done = 0
    for entry in tree:
        p = entry.get('path', '')
        if not any(p.startswith(d + '/') for d in DIRS):
            continue
        if entry.get('type') != 'blob':
            continue
        rel = p
        dest = os.path.join(BASE, rel.replace('/', os.sep))
        if os.path.exists(dest):
            continue
        try:
            download(p, dest)
            done += 1
            if done % 25 == 0:
                print(f'{done} files...')
        except Exception as e:
            print(f'FAIL {p}: {e}')
    print(f'done: {done} files')


if __name__ == '__main__':
    main()
