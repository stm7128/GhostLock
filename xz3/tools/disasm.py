import struct, json, sys
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
import os
_BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_KDIR = os.path.join(_BASE, 'artifacts', 'kernel')
data = open(os.path.join(_KDIR,'vmlinux.elf'),'rb').read()
def v2o(v):
    if 0xffffff8008080000 <= v < 0xffffff8008080000+0x1c573c0: return v-0xffffff8008080000+0x240
    if 0xffffff800a13b6e8 <= v < 0xffffff800a13b6e8+0x357b18: return v-0xffffff800a13b6e8+0x1c57600
    return None
syms=json.load(open(os.path.join(_KDIR,'kallsyms.json')))
by_addr = {}
for n,a in syms.items(): by_addr.setdefault(a, n)
md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
md.detail = True
def dis(addr, count):
    o = v2o(addr)
    code = data[o:o+count*4]
    for i in md.disasm(code, addr):
        tgt = None
        if i.mnemonic in ('bl','b') and i.op_str.startswith('#'):
            t = int(i.op_str[1:],16)
            tgt = f'  <{by_addr.get(t,"")}>' if t in by_addr else f'  <0x{t:x}>'
        print(f'{i.address:#x}: {i.mnemonic:10s} {i.op_str}{tgt or ""}')
if __name__ == '__main__':
    name = sys.argv[1]; count = int(sys.argv[2]) if len(sys.argv)>2 else 60
    addr = syms[name] if name in syms else int(name,16)
    if len(sys.argv)>3 and sys.argv[3]=='off': addr = 0xffffff8008080000+addr
    print(f'=== {name} @ {addr:#x} ===')
    dis(addr, count)
