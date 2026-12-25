import json
r = json.load(open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\master_crc.json'))
crcs = r['crcs']
for n in ['queue_work_on', '__cancel_work_sync', 'system_wq', 'flush_work',
          'queue_work', 'vzalloc', 'kzalloc', 'kvfree', 'vfree',
          'flush_workqueue', 'system_highpri_wq']:
    if n in crcs:
        print(f'{n} = 0x{crcs[n]:08x}')
    else:
        print(f'{n} = *** NOT FOUND ***')
