import lz4.frame, lz4.block, sys

src = open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\boot-unpacked\kernel.lz4hc', 'rb').read()
out = None
try:
    out = lz4.frame.decompress(src)
    print('frame decompressed', len(out))
except Exception as e:
    print('frame failed:', e)
if out is None:
    for size in (33000000, 35000000, 40000000, 45000000, 50000000, 60000000):
        try:
            out = lz4.block.decompress(src, uncompressed_size=size)
            print('block decompressed', len(out), 'guess', size)
            break
        except Exception:
            pass
if out is None:
    print('all block guesses failed')
    sys.exit(1)
open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\boot-unpacked\kernel.img', 'wb').write(out)
print('magic:', out[:4].hex())
idx = out.find(b'Linux version')
if idx >= 0:
    print('version string:', out[idx:idx + 220].split(b'\x00')[0].decode(errors='replace'))
