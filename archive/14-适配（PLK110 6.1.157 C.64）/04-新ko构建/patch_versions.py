#!/usr/bin/env python3
# 用新的 CRC 表替换模块源码里的 ____versions 数组（modpost 生成的那张表）
# 用法: patch_versions.py <源文件.c> <crc表.json> <输出.c>
import io, re, json, sys

src, crc_json, out = sys.argv[1], sys.argv[2], sys.argv[3]
crcs = json.load(io.open(crc_json, encoding='utf-8'))['crcs']
t = io.open(src, encoding='utf-8', newline='').read()

pat = re.compile(r'\{ 0x([0-9a-fA-F]{8}), "([^"]+)" \}')
missing, changed, total = [], 0, 0

def repl(m):
    global changed, total
    total += 1
    name = m.group(2)
    if name not in crcs:
        missing.append(name)
        return m.group(0)
    new = '%08x' % crcs[name]
    if new != m.group(1).lower():
        changed += 1
    return '{ 0x%s, "%s" }' % (new, name)

t2 = pat.sub(repl, t)
io.open(out, 'w', encoding='utf-8', newline='').write(t2)
print('____versions 共 %d 条：改写 %d 条，未变 %d 条，缺失 %d 条' % (total, changed, total - changed - len(missing), len(missing)))
if missing:
    print('  !! 缺失（新内核里没有这些符号的 CRC）：' + ', '.join(missing))
print('已输出: ' + out)
