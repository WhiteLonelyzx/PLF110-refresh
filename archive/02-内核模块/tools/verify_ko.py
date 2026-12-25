import struct
import json
import sys

KO = r'D:\一加ACE5竞速版刷机资料\14-紧急救援\屏幕超频\mtk-oc-build\out\PLF110_144_Mode.ko'
MASTER = json.load(open(r'D:\一加ACE5竞速版刷机资料\14-紧急救援\屏幕超频\mtk-oc-build\fw\master_crc.json'))
MASTER_CRCS = MASTER['crcs']
DEVICE_VERMAGIC = '6.1.134-android14-11-o-gdc14497d02db SMP preempt mod_unload modversions aarch64'


def parse_elf(path):
    data = open(path, 'rb').read()
    e_shoff = struct.unpack_from('<Q', data, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', data, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', data, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', data, 0x3E)[0]
    shdrs = []
    for i in range(e_shnum):
        shdrs.append(struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + i * e_shentsize))
    shstr_off = shdrs[e_shstrndx][4]
    def shname(idx):
        end = data.find(b'\x00', shstr_off + idx)
        return data[shstr_off + idx:end].decode(errors='replace')
    secs = {}
    symtab = strtab = None
    for i, sh in enumerate(shdrs):
        secs[shname(sh[0])] = sh
        if shname(sh[0]) == '.symtab':
            symtab = sh
        if shname(sh[0]) == '.strtab':
            strtab = sh
    symdata = data[symtab[4]:symtab[4] + symtab[5]]
    strdata = data[strtab[4]:strtab[4] + strtab[5]]
    syms = []
    for i in range(symtab[5] // 24):
        st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', symdata, i * 24)
        if not st_name:
            continue
        end = strdata.find(b'\x00', st_name)
        name = strdata[st_name:end].decode(errors='replace')
        foff = 0
        if 0 < st_shndx < len(shdrs):
            foff = shdrs[st_shndx][4] + st_value - shdrs[st_shndx][3]
        syms.append({'name': name, 'shndx': st_shndx, 'value': st_value,
                     'size': st_size, 'bind': st_info >> 4, 'type': st_info & 0xf,
                     'file_off': foff})
    return data, secs, syms


def main():
    data, secs, syms = parse_elf(KO)

    # 1. modinfo
    sh = secs['.modinfo']
    modinfo = data[sh[4]:sh[4] + sh[5]].split(b'\x00')
    fields = {}
    for f in modinfo:
        if b'=' in f:
            k, v = f.split(b'=', 1)
            fields[k.decode()] = v.decode()
    print('=== modinfo ===')
    for k in ('name', 'vermagic', 'depends', 'license', 'description'):
        print(f'  {k}: {fields.get(k, "<none>")}')
    assert fields.get('vermagic') == DEVICE_VERMAGIC, 'vermagic mismatch!'
    print('  vermagic OK (matches device .ko)')

    # 2. __versions table in module
    sh = secs.get('__versions')
    if not sh:
        print('NO __versions section!')
        return 1
    blob = data[sh[4]:sh[4] + sh[5]]
    versions = {}
    for off in range(0, len(blob) - 63, 64):
        crc, name = struct.unpack_from('<Q56s', blob, off)
        name = name.split(b'\x00')[0].decode()
        versions[name] = crc & 0xFFFFFFFF
    print(f'=== __versions: {len(versions)} entries ===')
    for n in sorted(versions):
        dev = MASTER_CRCS.get(n)
        ok = 'OK ' if dev == versions[n] else 'BAD'
        print(f'  {ok} {n}: 0x{versions[n]:08x}' +
              (f' (device 0x{dev:08x})' if dev != versions[n] else ''))
    bad = [n for n in versions if MASTER_CRCS.get(n) != versions[n]]
    print(f'BAD crc entries: {len(bad)}')
    for n in bad:
        print(f'  MISMATCH {n}: module=0x{versions[n]:08x} device='
              f'0x{MASTER_CRCS.get(n, 0):08x}')

    # 3. undefined symbols vs __versions coverage
    undef = [s['name'] for s in syms if s['shndx'] == 0
             and not s['name'].startswith('__kcfi')]
    missing = [u for u in undef if u not in versions]
    print(f'=== undefined symbols: {len(undef)} ===')
    for u in sorted(undef):
        print(f'  {"OK " if u in versions else "MISS"} {u}')
    print(f'missing CRC entries: {len(missing)}')

    # 4. KCFI typeid preambles: non-LTO KCFI embeds a 4-byte typeid directly
    #    before each indirectly-called function (no named __kcfi_typeid_*
    #    symbols in that encoding). The kernel checks these at its call sites
    #    (kprobe trampoline, comp->funcs->io_cmd, ...).
    handler_names = ('porch_pre', 'pex_entry', 'pex_ret', 'detect_pre',
                     'pgm_entry', 'pgm_ret', 'enum_entry', 'enum_ret',
                     'param_entry', 'param_ret',
                     'doze_en_ret', 'doze_dis_ret',
                     'ofp_entry', 'ofp_ret', 'vref_ret', 'iocmd_pre')

    checked = with_typeid = 0
    print('=== kcfi typeids ===')
    for s in syms:
        if s['type'] != 2 or s['shndx'] == 0 or s['name'] not in handler_names:
            continue
        off = s['file_off']
        typeid = struct.unpack_from('<I', data, off - 4)[0]
        checked += 1
        if typeid not in (0, 0xFFFFFFFF):
            with_typeid += 1
        print(f'  {s["name"]}: typeid=0x{typeid:08x}')
    kcfi_ok = checked > 0 and with_typeid == checked
    print(f'  {with_typeid}/{checked} handlers carry a typeid')

    # 5. arm64 per-task stack canary offset must match the device modules
    #    (mrs xN, sp_el0 ; ldr xM, [xN, #OFFSET]); the stock modules use 1592.
    text_sec = None
    for name, sh in secs.items():
        if name == '.text':
            text_sec = sh
    canary = {}
    if text_sec:
        code = data[text_sec[4]:text_sec[4] + text_sec[5]]
        for off in range(0, len(code) - 8, 4):
            ins = struct.unpack_from('<I', code, off)[0]
            if (ins & 0xFFFFFFE0) != 0xD5384100:  # mrs xN, sp_el0
                continue
            n = ins & 0x1F
            nxt = struct.unpack_from('<I', code, off + 4)[0]
            if (nxt & 0xFFC00000) == 0xF9400000 and ((nxt >> 5) & 0x1F) == n:
                imm = ((nxt >> 10) & 0xFFF) * 8
                canary[imm] = canary.get(imm, 0) + 1
    print('=== stack canary ===')
    print(f'  sp_el0 loads: {canary}')
    canary_ok = (not canary) or (max(canary, key=canary.get) == 1592)

    # 6. module arch/init/exit sanity
    print('=== sections ===')
    for n in ('.gnu.linkonce.this_module', '.text', '__versions', '.modinfo',
              '__ksymtab_strings'):
        print(f'  {n}: {"present" if n in secs else "MISSING"}')

    ret = 1 if (bad or missing or not kcfi_ok or not canary_ok or
                fields.get('vermagic') != DEVICE_VERMAGIC) else 0
    print(f'\nRESULT: {"PASS" if ret == 0 else "FAIL"}')
    return ret


if __name__ == '__main__':
    sys.exit(main())
