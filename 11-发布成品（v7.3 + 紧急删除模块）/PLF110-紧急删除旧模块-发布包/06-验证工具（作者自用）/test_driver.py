#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
PLF110 修复包真机验证驱动（分阶段执行，命令行走 ASCII，避免 adb 中文 panic）

用法：
    python test_driver.py prepare    # 备份并移除 v7.3 → 装入两个旧模块 → 校验字节（然后重启，验证管理器闪退复现）
    python test_driver.py repair     # 装入修复包 → 校验字节（然后重启，让它在开机时执行）
    python test_driver.py verify     # 重启后：检查旧模块是否被删、修复包是否自删、报告是否正确
    python test_driver.py restore    # 还原 v7.3 模块
"""
import subprocess, sys, os, hashlib, io, shutil, time

ADB = r'C:\Android\adb.exe'
KIT = r'C:\pt\test_kit'
BAD1 = os.path.join(KIT, 'bad', 'plf110_144')
BAD2 = os.path.join(KIT, 'bad', 'plf110_144_unlock')
REPAIR = r'C:\pt\repair_mod\plf110_repair'
BACKUP = os.path.join(KIT, 'backup_v73')
SHOW = os.path.join(KIT, 'out', 'show.sh')

MD = '/data/adb/modules'
STATE = '/data/adb/plf110_refresh'


def run(args, timeout=180):
    p = subprocess.run(args, capture_output=True, timeout=timeout)
    out = (p.stdout or b'').decode('utf-8', 'replace') + (p.stderr or b'').decode('utf-8', 'replace')
    return p.returncode, out.strip()


def root(cmd, timeout=180):
    assert "'" not in cmd, '命令里不能有单引号: ' + cmd
    return run([ADB, 'shell', "su -c '" + cmd + "'"], timeout)


def push(src, dst):
    return run([ADB, 'push', src, dst], 600)


def pull(src, dst):
    return run([ADB, 'pull', src, dst], 600)


def md5_local(p):
    h = hashlib.md5()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def md5_dev(p):
    rc, out = root('md5sum ' + p)
    for tok in out.split():
        if len(tok) == 32:
            return tok
    return ''


def banner(t):
    print('\n' + '=' * 68)
    print('  ' + t)
    print('=' * 68)


def check(label, ok, extra=''):
    print('  [%s] %s %s' % ('PASS' if ok else 'FAIL', label, extra))
    return ok


def phase_prepare():
    banner('阶段 1/4：备份 v7.3 → 移除 → 装入两个问题模块')
    fails = []

    print('\n[1] 现状快照')
    rc, out = root('ls ' + MD)
    print('  设备上的模块: ' + ' '.join(out.split()))
    rc, st = root('cat /sys/module/plf110_144_mode/parameters/status')
    if 'verified=' in st:
        v = 'verified=1' if 'verified=1' in st else 'verified=0'
        print('  当前 144Hz 模块状态: ' + v)
    else:
        print('  当前 144Hz 模块: 未加载')

    print('\n[2] 备份 v7.3 模块 + 状态目录到电脑')
    os.makedirs(BACKUP, exist_ok=True)
    rc, out = root('rm -rf /sdcard/_pull; cp -r ' + MD + '/plf110_refresh /sdcard/_pull; chmod -R 755 /sdcard/_pull; echo OK')
    if 'OK' in out:
        shutil.rmtree(BACKUP, ignore_errors=True)
        os.makedirs(BACKUP, exist_ok=True)
        pull('/sdcard/_pull', BACKUP)
        # adb pull 的落点可能是 BACKUP\_pull 或直接铺在 BACKUP 下，统一成 BACKUP\_pull
        flat = os.path.join(BACKUP, '_pull')
        if not os.path.isdir(flat):
            os.makedirs(flat, exist_ok=True)
            for item in os.listdir(BACKUP):
                if item == '_pull':
                    continue
                shutil.move(os.path.join(BACKUP, item), os.path.join(flat, item))
        n = sum(len(fs) for _, _, fs in os.walk(flat))
        need = [f for f in ['module.prop', 'post-fs-data.sh', 'service.sh', 'ko'] if os.path.exists(os.path.join(flat, f))]
        print('  已备份 %d 个文件 -> %s' % (n, flat))
        print('  关键文件: ' + ' '.join(need))
        if len(need) < 4:
            fails.append('备份内容不完整')
    else:
        fails.append('备份 v7.3 失败: ' + out)
    root('rm -rf /sdcard/_pull')

    print('\n[3] 移除 v7.3（rmmod + 删目录 + 删状态目录）')
    root('rmmod plf110_144_mode')
    rc, out = root('rm -rf ' + MD + '/plf110_refresh ' + STATE + '; ls ' + MD)
    print('  剩余模块: ' + ' '.join(out.split()))
    ok = 'plf110_refresh' not in out
    if not check('v7.3 模块已移除', ok):
        fails.append('v7.3 未删干净')

    print('\n[4] 装入两个问题模块（保留 BOM/CRLF 原样）')
    for src, dst, name in [(BAD1, MD + '/plf110_144', 'plf110_144'),
                           (BAD2, MD + '/plf110_144_unlock', 'plf110_144_unlock')]:
        root('rm -rf ' + dst)
        rc, out = push(src, dst)
        root('chmod -R 755 ' + dst)
        lm = md5_local(os.path.join(src, 'module.prop'))
        dm = md5_dev(dst + '/module.prop')
        ok = (lm == dm and lm != '')
        if not check('%s 已装入且 module.prop 字节一致' % name, ok, '(md5 %s)' % lm[:12]):
            fails.append(name + ' 字节不一致')
        rc, b = root('od -An -tu1 -N3 ' + dst + '/module.prop')
        print('        设备上前 3 字节: %s' % ' '.join(b.split()))

    print('\n[5] 结果')
    if fails:
        print('  存在失败项: ' + '; '.join(fails))
        return 1
    print('  ✅ 阶段 1 完成。现在请重启手机，然后打开 KernelSU 管理器：')
    print('     · 若模块列表一划到 PLF110 超频 那张卡片就闪退 / 点卸载也闪退 -> 问题复现成功')
    print('     · 复现后告诉我，我跑阶段 2（装入修复包）')
    return 0


def phase_repair():
    banner('阶段 2/4：装入修复包 v1.3')
    fails = []
    print('\n[1] 设备当前模块')
    rc, out = root('ls ' + MD)
    print('  ' + ' '.join(out.split()))

    print('\n[2] 推入修复包')
    dst = MD + '/plf110_repair'
    root('rm -rf ' + dst)
    rc, out = push(REPAIR, dst)
    root('chmod -R 755 ' + dst)
    for f in ['module.prop', 'post-fs-data.sh', 'service.sh']:
        lm = md5_local(os.path.join(REPAIR, f))
        dm = md5_dev(dst + '/' + f)
        if not check('%-18s 字节一致' % f, lm == dm and lm != '', md5_short(lm)):
            fails.append(f)
    rc, out = root('ls ' + dst)
    print('  设备上修复包内容: ' + ' '.join(out.split()))

    print('\n[3] 结果')
    if fails:
        print('  存在失败项: ' + '; '.join(fails))
        return 1
    print('  ✅ 阶段 2 完成。请重启手机，然后告诉我，我跑阶段 3（验证结果）')
    return 0


def md5_short(h):
    return '(md5 %s)' % h[:12] if h else '(md5 读取失败)'


def phase_verify():
    banner('阶段 3/4：验证修复结果')
    fails = []
    print('\n[1] 报告与目录状态（用设备端脚本读取，避免中文命令行）')
    run([ADB, 'push', SHOW, '/data/adb/show.sh'])
    rc, out = root('sh /data/adb/show.sh')
    print(out)

    print('\n[2] 判定')
    ok1 = ('GONE     plf110_144' in out)
    ok2 = ('GONE     plf110_144_unlock' in out)
    ok3 = ('GONE     plf110_repair' in out)
    ok4 = ('已删除' in out)
    if not check('旧内核模块 plf110_144 已被删除', ok1): fails.append('plf110_144 仍在')
    if not check('旧同步模块 plf110_144_unlock 已被删除', ok2): fails.append('plf110_144_unlock 仍在')
    if not check('修复包已自动移除自己', ok3): fails.append('plf110_repair 仍在（自删未生效）')
    if not check('报告里出现「已删除」记录', ok4): fails.append('报告内容异常')

    print('\n[3] 结果')
    if fails:
        print('  ❌ 未通过: ' + '; '.join(fails))
        return 1
    print('  ✅ 阶段 3 全部通过：修复包按预期工作')
    print('     请再打开一次 KernelSU 管理器确认不再闪退（卡片已消失）')
    print('     然后告诉我，我跑阶段 4 还原 v7.3')
    return 0


def phase_restore():
    banner('阶段 4/4：还原 v7.3 模块')
    fails = []
    src = os.path.join(BACKUP, '_pull')
    if not os.path.isdir(src):
        print('  ❌ 找不到备份: ' + src)
        return 1
    dst = MD + '/plf110_refresh'
    root('rm -rf ' + dst)
    rc, out = push(src, dst)
    root('chmod -R 755 ' + dst)
    for f in ['module.prop', 'post-fs-data.sh', 'service.sh', 'panel_adapt.sh']:
        lm = md5_local(os.path.join(src, f))
        dm = md5_dev(dst + '/' + f)
        if not check('%-18s 字节一致' % f, lm == dm and lm != ''):
            fails.append(f)
    root('rm -rf ' + STATE + '; mkdir -p ' + STATE)
    print('\n  结果: ' + ('存在失败项: ' + '; '.join(fails) if fails else '✅ v7.3 已还原，请重启手机确认 144Hz 正常'))
    return 1 if fails else 0


if __name__ == '__main__':
    act = sys.argv[1] if len(sys.argv) > 1 else ''
    fn = {'prepare': phase_prepare, 'repair': phase_repair, 'verify': phase_verify, 'restore': phase_restore}.get(act)
    if not fn:
        print(__doc__)
        sys.exit(2)
    sys.exit(fn())
