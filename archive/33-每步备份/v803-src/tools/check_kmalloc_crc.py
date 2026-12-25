import json
r = json.load(open(r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\master_crc.json'))
crcs = r['crcs']
for n in ['__kmalloc', 'kmalloc_trace', 'kmalloc_caches', 'kfree',
          'drm_mode_destroy', 'kref_init', 'init_rcu_head',
          '__list_add_valid', '__list_del_entry_valid',
          'drm_mode_object_put', 'devm_kfree']:
    print(f'{n}: 0x{crcs[n]:08x}' if n in crcs else f'{n}: NOT FOUND')
