import struct, os, glob, json, sys

def parse_versions(path):
    with open(path, 'rb') as f:
        data = f.read()
    if data[:4] != b'\x7fELF':
        return {}
    e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', data, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', data, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
    if e_shoff == 0 or e_shoff + e_shnum * e_shentsize > len(data):
        return {}
    shdrs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        shdrs.append(struct.unpack_from('<IIQQQQIIQQ', data, off))
    shstr_off = shdrs[e_shstrndx][4]
    def shname(idx):
        end = data.find(b'\x00', shstr_off + idx)
        return data[shstr_off + idx:end].decode(errors='replace')
    out = {}
    for sh in shdrs:
        if shname(sh[0]) == '__versions':
            blob = data[sh[4]:sh[4] + sh[5]]
            for off in range(0, len(blob) - 63, 64):
                crc, name = struct.unpack_from('<Q56s', blob, off)
                name = name.split(b'\x00')[0].decode()
                out[name] = crc & 0xFFFFFFFF
            break
    return out

roots = [r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules']
# optionally include vendor_dlkm if extracted
extra = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vendor_dlkm_x\lib\modules'
if os.path.isdir(extra):
    roots.append(extra)

master = {}   # symbol -> crc
sources = {}  # symbol -> [files]
count = 0
for root in roots:
    for p in glob.glob(os.path.join(root, '*.ko')):
        count += 1
        try:
            v = parse_versions(p)
        except Exception:
            continue
        for name, crc in v.items():
            if name in master and master[name] != crc:
                sources.setdefault(name, []).append(os.path.basename(p) + f'(0x{crc:08x})')
                continue
            master[name] = crc
            sources.setdefault(name, []).append(os.path.basename(p))

with open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\master_crc.json', 'w') as f:
    json.dump({'count': len(master), 'crcs': master, 'sources': sources}, f, indent=1)
print(f'scanned {count} modules, {len(master)} unique symbols')

need = ['module_layout', '_printk', 'copy_from_kernel_nofault',
        '__list_add_valid', '__list_del_entry_valid',
        '__list_add_valid_or_report', '__list_del_entry_valid_or_report',
        'alt_cb_patch_nops', 'memcpy', 'memset', 'strlcpy', 'strnlen', 'strlen', 'strncmp',
        'scnprintf', 'snprintf', 'sprintf', 'sscanf',
        'mutex_lock', 'mutex_unlock', 'try_module_get', 'module_put',
        'drm_mode_set_name', 'drm_mode_vrefresh', 'drm_mode_duplicate',
        'drm_mode_probed_add', 'drm_mode_copy', 'drm_mode_equal',
        'drm_kms_helper_connector_hotplug_event', 'drm_kms_helper_hotplug_event',
        'register_kprobe', 'unregister_kprobe', 'register_kretprobe',
        'unregister_kretprobe', 'kprobe_enable', 'kallsyms_lookup_name',
        'find_panel_ctx', 'find_panel_ext', 'mtk_panel_ext_create',
        'mipi_dsi_dcs_write_buffer', 'mipi_dsi_generic_write',
        'usleep_range_state', 'get_boot_mode', 'lcdinfo_notify',
        'regulator_enable', 'regulator_disable', 'devm_kmalloc', 'kfree',
        'kmalloc', 'of_find_backlight_by_node', 'gpiod_set_value',
        '__stack_chk_fail', 'fortify_panic', 'arm64_use_ng_mappings']
print()
print('=== needed symbols ===')
for n in need:
    if n in master:
        print(f'{n} = 0x{master[n]:08x}   (from {sources[n][0]})')
    else:
        print(f'{n} = *** NOT FOUND in {count} modules ***')
