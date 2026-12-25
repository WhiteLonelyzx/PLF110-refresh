import gzip, sys, io
img_path, out_cfg = sys.argv[1], sys.argv[2]
data = open(img_path, 'rb').read()
i = data.find(b'IKCFG_ST')
e = data.find(b'IKCFG_ED', i)
if i < 0 or e < 0:
    print('未找到 IKCONFIG'); sys.exit(1)
cfg = gzip.decompress(data[i + 8:e])
open(out_cfg, 'wb').write(cfg)
txt = cfg.decode('utf-8', 'replace')
lines = txt.splitlines()
print('配置提取成功: %d 行 -> %s' % (len(lines), out_cfg))
keys = ['CONFIG_LOCALVERSION','CONFIG_IKCONFIG','CONFIG_MODVERSIONS','CONFIG_MODVERSIONS_BASIC',
        'CONFIG_MODULE_SIG','CONFIG_MODULE_SIG_FORCE','CONFIG_MODULE_FORCE_LOAD','CONFIG_MODULES',
        'CONFIG_MODULE_UNLOAD','CONFIG_KALLSYMS','CONFIG_KALLSYMS_ALL','CONFIG_KPROBES',
        'CONFIG_PROC_KCORE','CONFIG_CFI_CLANG','CONFIG_LTO_CLANG','CONFIG_CC_IS_CLANG',
        'CONFIG_CLANG_VERSION','CONFIG_CC_VERSION_TEXT','CONFIG_ARM64_PTR_AUTH','CONFIG_ARM64_BTI',
        'CONFIG_ARM64_VA_BITS','CONFIG_RANDOMIZE_BASE','CONFIG_STRICT_MODULE_RWX','CONFIG_PREEMPT',
        'CONFIG_SMP','CONFIG_ARM64_LSE_ATOMICS','CONFIG_UNWINDER','CONFIG_DEBUG_INFO',
        'CONFIG_MODULE_COMPRESS','CONFIG_MTK_DISPLAY','CONFIG_DRM_MEDIATEK']
print('=== 关键配置对比（他 vs 我们 C.60）===')
ours = {}
try:
    for l in io.open(r'C:\mtkoc\fw\kconfig-running.txt', encoding='utf-8', errors='replace'):
        if '=' in l: ours[l.split('=')[0].strip()] = l.strip()
except Exception:
    pass
for l in lines:
    k = l.split('=')[0].strip()
    if k in keys:
        mark = ''
        if k in ours:
            mark = '  [与C.60相同]' if ours[k] == l else '  [与C.60不同: %s]' % ours[k]
        print('  %s%s' % (l.strip(), mark))
