import struct
from collections import Counter

KO = r'D:\PLF110-144Hz资料汇总\10-工作目录归档\mtkoc（内核模块构建工作区，原C盘）\fw\vboot-ramdisk\lib\modules\mediatek-drm.ko'
data = open(KO, 'rb').read()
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
text = None
for sh in shdrs:
    if shname(sh[0]) == '.text':
        text = sh
        break
code = data[text[4]:text[4] + text[5]]
print('text size', len(code))

# MRS xN, SP_EL0  => 0xd5384100 | N   (opcode 0xd5384100)
# LDR xM, [xN, #imm12*8] => 0xf9400000 | (imm12<<10) | (N<<5) | M
n_mrs = 0
offsets = Counter()
for off in range(0, len(code) - 8, 4):
    ins = struct.unpack_from('<I', code, off)[0]
    if (ins & 0xFFFFFFE0) == 0xD5384100:  # mrs xN, sp_el0
        n = ins & 0x1F
        nxt = struct.unpack_from('<I', code, off + 4)[0]
        # ldr xM, [xN, #imm]
        if (nxt & 0xFFC00000) == 0xF9400000:
            rn = (nxt >> 5) & 0x1F
            imm = ((nxt >> 10) & 0xFFF) * 8
            if rn == n:
                n_mrs += 1
                offsets[imm] += 1
print('mrs sp_el0 count:', n_mrs)
print('dominant canary offsets:', offsets.most_common(6))
