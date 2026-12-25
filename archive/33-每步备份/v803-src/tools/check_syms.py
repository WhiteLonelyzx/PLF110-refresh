import json

r = json.load(open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\mediatek-drm.ko.json'))
sym = r['symbols']
print('=== mediatek-drm.ko symbols ===')
for n in ['mtk_dsi_porch_setting', 'mtk_dsi_io_cmd', 'mtk_ddp_comp_io_cmd',
          'get_mode_enum', 'mtk_drm_crtc_mode_switch', 'mtk_dsi_set_mode',
          'mtk_dsi_config_full', 'mtk_dsi_start', 'mtk_dsi_wait_irq_done',
          'mtk_dsi_set_timing', 'mtk_dsi_rxtx_control']:
    if n in sym:
        s = sym[n]
        print(f'{n}: addr={s["addr"]:#x} size={s["size"]} type={s["type"]} bind={s["bind"]} shndx={s["shndx"]}')
    else:
        print(f'{n}: NOT DEFINED')

# search for symbols containing 'porch' or 'io_cmd'
print()
print('--- symbols containing porch/io_cmd/get_mode ---')
for n, s in sym.items():
    if any(k in n for k in ('porch', 'io_cmd', 'mode_enum')):
        print(f'  {n}: addr={s["addr"]:#x} size={s["size"]} bind={s["bind"]} shndx={s["shndx"]}')

print()
r2 = json.load(open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\aa600_p_3_a0025_vdo_panel.ko.json'))
sym2 = r2['symbols']
print('=== aa600_p3_vdo_panel.ko non-local symbols ===')
for n, s in sorted(sym2.items()):
    if n.startswith('$') or n.startswith('__'):
        continue
    print(f'  {n}: addr={s["addr"]:#x} size={s["size"]} type={s["type"]} bind={s["bind"]} shndx={s["shndx"]}')
