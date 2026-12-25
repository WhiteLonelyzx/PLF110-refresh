import gzip, sys

data = open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\boot-unpacked\kernel.img', 'rb').read()
idx = data.find(b'IKCFG_ST')
end = data.find(b'IKCFG_ED', idx)
blob = data[idx + 8:end]
try:
    cfg = gzip.decompress(blob)
except Exception as e:
    print('gzip fail:', e)
    sys.exit(1)
open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\boot-unpacked\kernel.config', 'wb').write(cfg)
txt = cfg.decode('utf-8', errors='replace')
lines = txt.splitlines()
print('total lines:', len(lines))
print('=== first 8 ===')
for l in lines[:8]:
    print(l)
print('=== key configs ===')
for l in lines:
    if l.startswith(('CONFIG_LOCALVERSION', 'CONFIG_IKCONFIG', 'CONFIG_MODVERSIONS',
                     'CONFIG_MODULE_SIG', 'CONFIG_MODULE_FORCE_LOAD', 'CONFIG_KALLSYMS',
                     'CONFIG_ARM64_PTR_AUTH', 'CONFIG_ARM64_BTI', 'CONFIG_UNWINDER',
                     'CONFIG_LTO', 'CONFIG_CFI', 'CONFIG_CFI_CLANG', 'CONFIG_MODULES',
                     'CONFIG_MODULE_UNLOAD', 'CONFIG_MODULE_COMPRESS', 'CONFIG_PREEMPT',
                     'CONFIG_SMP', 'CONFIG_KPROBES', 'CONFIG_MTK_DISPLAY', 'CONFIG_DRM_MTK',
                     'CONFIG_OPLUS', 'CONFIG_CC_VERSION_TEXT', 'CONFIG_GCC_VERSION',
                     'CONFIG_CLANG_VERSION', 'CONFIG_CC_IS_CLANG', 'CONFIG_CC_IS_GCC',
                     'CONFIG_AS_IS_LLVM', 'CONFIG_ARCH_MT6989', 'CONFIG_ARM64_VA_BITS',
                     'CONFIG_RANDOMIZE_BASE', 'CONFIG_STRICT_KERNEL_RWX')):
        print(l)
