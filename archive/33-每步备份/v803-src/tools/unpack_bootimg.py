#!/usr/bin/env python3
"""Minimal Android boot image parser (header v0-v4) - extracts kernel/ramdisk/dtb."""
import struct, sys, os, math

def align_up(x, a):
    return ((x + a - 1) // a) * a

def main(path, outdir):
    os.makedirs(outdir, exist_ok=True)
    with open(path, 'rb') as f:
        data = f.read()
    magic = data[0:8]
    assert magic == b'ANDROID!', f'bad magic {magic}'
    ver = struct.unpack_from('<I', data, 40)[0]
    print(f'header_version={ver} total={len(data)}')
    if ver <= 2:
        kernel_size = struct.unpack_from('<I', data, 8)[0]
        ramdisk_size = struct.unpack_from('<I', data, 16)[0]
        second_size = struct.unpack_from('<I', data, 24)[0]
        page_size = struct.unpack_from('<I', data, 36)[0]
        dtb_size = struct.unpack_from('<I', data, 1632)[0] if ver == 2 else 0
        hdr_pages = 1
        if ver == 2:
            # dtb comes after second; header spans 2 pages when dtb fields present
            hdr_pages = 2
        kern_off = page_size * hdr_pages
        ram_off = kern_off + align_up(kernel_size, page_size)
        sec_off = ram_off + align_up(ramdisk_size, page_size)
        dtb_off = sec_off + align_up(second_size, page_size)
        os_version = struct.unpack_from('<I', data, 32)[0]
    else:  # v3/v4
        kernel_size = struct.unpack_from('<I', data, 8)[0]
        ramdisk_size = struct.unpack_from('<I', data, 12)[0]
        os_version = struct.unpack_from('<I', data, 16)[0]
        header_size = struct.unpack_from('<I', data, 20)[0]
        page_size = 4096
        dtb_size = struct.unpack_from('<I', data, 1572)[0] if ver == 3 else 0
        hdr_pages = math.ceil(header_size / page_size)
        kern_off = page_size * hdr_pages
        ram_off = kern_off + align_up(kernel_size, page_size)
        dtb_off = ram_off + align_up(ramdisk_size, page_size)

    def sniff(buf, name):
        ext = 'bin'
        if buf[:4] == b'\x7fELF':
            ext = 'elf'
        elif buf[:2] == b'\x1f\x8b':
            ext = 'gz'
        elif buf[:4] == b'\x04\x22\x4d\x18':
            ext = 'lz4'
        elif buf[:4] == b'\x02\x21\x4c\x18':
            ext = 'lz4hc'
        elif buf[:4] == b'XZ\x00\x00' or buf[:6] == b'\xfd7zXZ\x00':
            ext = 'xz'
        elif buf[:4] == b'\x28\xb5\x2f\xfd':
            ext = 'zst'
        fn = os.path.join(outdir, f'{name}.{ext}')
        with open(fn, 'wb') as f:
            f.write(buf)
        print(f'{name}: {len(buf)} bytes -> {fn} ({ext})')

    sniff(data[kern_off:kern_off+kernel_size], 'kernel')
    if ramdisk_size:
        sniff(data[ram_off:ram_off+ramdisk_size], 'ramdisk')
    if dtb_size:
        sniff(data[dtb_off:dtb_off+dtb_size], 'dtb')
    osv = os_version
    print(f'os_version_raw=0x{osv:08x} (aosp {osv>>11}.{(osv>>3)&0xff}.{osv&7})')
    return 0

if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2]))
