import struct,json
from capstone import *
import os
_BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_KDIR = os.path.join(_BASE, 'artifacts', 'kernel')
data=open(os.path.join(_KDIR,'vmlinux.elf'),'rb').read()
def v2o(v):
    if 0xffffff8008080000<=v<0xffffff8008080000+0x1c573c0: return v-0xffffff8008080000+0x240
    if 0xffffff800a13b6e8<=v<0xffffff800a13b6e8+0x357b18: return v-0xffffff800a13b6e8+0x1c57600
syms=json.load(open(os.path.join(_KDIR,'kallsyms.json')))
md=Cs(CS_ARCH_ARM64,CS_MODE_ARM)
INIT=syms['init_task']
cands=[]
for name in syms:
    if name.startswith(('sysrq','__handle_sysrq','show_state','show_all','debug_show_all_locks','show_regs','zap_pid_ns_processes','reboot','do_coredump')): pass
# scan functions that walk process list: sysrq showState: show_state_filter
for name in ['show_state_filter','debug_show_all_locks','zap_pid_ns_processes','__reboot','do_coredump','show_free_areas']:
    if name not in syms: continue
    a=syms[name];o=v2o(a)
    if o is None: continue
    ins=list(md.disasm(data[o:o+300*4],a))
    for idx,i in enumerate(ins):
        # adrp + ldr/add pair to init_task page
        if i.mnemonic=='adrp':
            page=int(i.op_str.split('#')[1],16)
            if page == INIT & ~0xfff:
                # next insns add offset
                for j in ins[idx+1:idx+4]:
                    if j.mnemonic in ('add','ldr'):
                        off=int(j.op_str.split('#')[-1].rstrip(']'),16)
                        print(f'{name}: {i.address:#x}: adrp {i.op_str} ; {j.mnemonic} {j.op_str} -> target {page+off:#x} (init_task+{(page+off)-INIT:#x})')
