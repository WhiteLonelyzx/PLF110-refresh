#!/usr/bin/env python3
# 纯 Python LZ4 legacy 解压（Android boot 内核镜像常用格式，magic 02 21 4C 18）
import struct, sys

def lz4_block_decompress(src):
    out = bytearray()
    i, n = 0, len(src)
    while i < n:
        token = src[i]; i += 1
        lit_len = token >> 4
        if lit_len == 15:
            while True:
                b = src[i]; i += 1
                lit_len += b
                if b != 255:
                    break
        out += src[i:i + lit_len]; i += lit_len
        if i >= n:
            break
        offset = src[i] | (src[i + 1] << 8); i += 2
        if offset == 0:
            raise ValueError('bad offset 0 at %d' % i)
        mlen = token & 0xF
        if mlen == 15:
            while True:
                b = src[i]; i += 1
                mlen += b
                if b != 255:
                    break
        mlen += 4
        start = len(out) - offset
        if start < 0:
            raise ValueError('bad match start at %d' % i)
        for k in range(mlen):
            out.append(out[start + k])
    return bytes(out)

def lz4_legacy_decompress(data):
    if data[:4] != b'\x02\x21\x4c\x18':
        raise ValueError('not legacy format: %s' % data[:4].hex())
    i, out = 4, bytearray()
    blocks = 0
    while i + 4 <= len(data):
        size = struct.unpack_from('<I', data, i)[0]; i += 4
        if size == 0:
            break
        blk = data[i:i + size]; i += size
        out += lz4_block_decompress(blk)
        blocks += 1
    print('  LZ4 legacy: %d 个压缩块, %d -> %d 字节' % (blocks, len(data), len(out)))
    return bytes(out)

if __name__ == '__main__':
    src, dst = sys.argv[1], sys.argv[2]
    data = open(src, 'rb').read()
    print('输入: %s (%d 字节)' % (src, len(data)))
    out = lz4_legacy_decompress(data)
    open(dst, 'wb').write(out)
    print('输出: %s (%d 字节)' % (dst, len(out)))
    i = out.find(b'Linux version')
    if i >= 0:
        j = out.find(b'\x00', i)
        print('  内核版本串: ' + out[i:j].decode('utf-8', 'replace'))
    else:
        print('  (未找到 Linux version 字符串)')
    # 存储配置检测（IKCONFIG）
    print('  含 IKCONFIG magic: %s' % ('是' if b'IKCFG_ST' in out else '否'))
