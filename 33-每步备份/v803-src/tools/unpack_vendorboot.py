import struct, math, os, sys

def align_up(x, a):
    return ((x + a - 1) // a) * a

def main(path, outdir):
    os.makedirs(outdir, exist_ok=True)
    with open(path, 'rb') as f:
        data = f.read()
    magic = data[0:8]
    page_size = 4096
    if magic == b'VNDRBOOT':
        ver = struct.unpack_from('<I', data, 8)[0]
        print(f'VNDRBOOT header_version={ver}')
        # v3/v4 vendor boot header layout (AOSP mkbootimg):
        # 0: magic[8]
        # 8: header_version (u32)
        # 12: page_size (u32)
        # 16: kernel_addr (u32)
        # 20: ramdisk_addr (u32)
        # 24: vendor_ramdisk_size (u32)
        # 28: cmdline[2048]
        # 2076: tags_addr (u32)
        # 2080: name[16]
        # 2096: header_size (u32)
        # 2100: dtb_size (u32)
        # 2104: dtb_addr (u64)
        page_size = struct.unpack_from('<I', data, 12)[0]
        vendor_ramdisk_size = struct.unpack_from('<I', data, 24)[0]
        header_size = struct.unpack_from('<I', data, 2096)[0]
        dtb_size = struct.unpack_from('<I', data, 2100)[0]
        print(f'page_size={page_size} vendor_ramdisk_size={vendor_ramdisk_size} '
              f'header_size={header_size} dtb_size={dtb_size}')
        hdr_pages = math.ceil(header_size / page_size)
        # vendor ramdisk is at offset hdr_pages*page_size
        vram_off = hdr_pages * page_size
        vram = data[vram_off:vram_off + vendor_ramdisk_size]
        with open(os.path.join(outdir, 'vendor_ramdisk.img'), 'wb') as f:
            f.write(vram)
        print(f'vendor ramdisk: {len(vram)} bytes, magic {vram[:8].hex()}')
        # dtb after ramdisk
        dtb_off = vram_off + align_up(vendor_ramdisk_size, page_size)
        with open(os.path.join(outdir, 'vendor_dtb.img'), 'wb') as f:
            f.write(data[dtb_off:dtb_off + dtb_size])
        print(f'dtb: {dtb_size} bytes')
        # v4: vendor ramdisk table at dtb_off + align_up(dtb_size)
        if ver >= 4:
            tbl_off = dtb_off + align_up(dtb_size, page_size)
            v4_ramdisk_table_size = struct.unpack_from('<I', data, 2108)[0]
            v4_ramdisk_table_entry_num = struct.unpack_from('<I', data, 2112)[0]
            v4_ramdisk_table_entry_size = struct.unpack_from('<I', data, 2116)[0]
            print(f'v4 table at {tbl_off}: size={v4_ramdisk_table_size} '
                  f'entries={v4_ramdisk_table_entry_num} entry_size={v4_ramdisk_table_entry_size}')
    else:
        print('not VNDRBOOT, magic:', magic)

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
