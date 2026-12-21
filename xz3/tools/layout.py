import struct, json
from capstone import *
import os
_BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_KDIR = os.path.join(_BASE, 'artifacts', 'kernel')
data = open(os.path.join(_KDIR,'vmlinux.elf'),'rb').read()
def v2o(v):
    if 0xffffff8008080000<=v<0xffffff8008080000+0x1c573c0: return v-0xffffff8008080000+0x240
    if 0xffffff800a13b6e8<=v<0xffffff800a13b6e8+0x357b18: return v-0xffffff800a13b6e8+0x1c57600
syms=json.load(open(os.path.join(_KDIR,'kallsyms.json')))
md=Cs(CS_ARCH_ARM64,CS_MODE_ARM)
def code(name,n=150):
    a=syms[name]; o=v2o(a)
    return list(md.disasm(data[o:o+n*4],a))

# 1) sched_fork / dup_task_struct -> copy of comm? use copy_process? easier: __sched_setscheduler? 
# Use wake_up_new_task? no. Use __put_task_struct? no.
# comm: proc_task_name or __get_task_comm
for fn in ['__get_task_comm','get_task_comm']:
    if fn in syms:
        print('==',fn)
        for i in code(fn,12): print(f'{i.address:#x}: {i.mnemonic:6s} {i.op_str}')
# 2) prio: rt_mutex_getprio
print('== rt_mutex_getprio')
for i in code('rt_mutex_getprio',12): print(f'{i.address:#x}: {i.mnemonic:6s} {i.op_str}')
# 3) cred: commit_creds start (BUG_ON(task->cred != old) etc)
print('== commit_creds')
for i in code('commit_creds',45): print(f'{i.address:#x}: {i.mnemonic:6s} {i.op_str}')
# 4) tasks list: init_task.tasks next should point to kthreadd; but use for_each_process in e.g. sysrq? use 'walk_process_tree'?
