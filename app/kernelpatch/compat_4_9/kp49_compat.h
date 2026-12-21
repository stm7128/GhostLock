/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * kp49_compat.h — KernelPatch LKM / OPPO A5 (msm-4.9.82, arm64) 设备兼容层
 *
 * 这是**交付级**兼容层，不是 2026-11-06 静态试编用的 kp49_api.h 编译期探针。
 * 注入方式：Kbuild 的 ccflags-y += -include $(KP_LKM_DIR)/compat_4_9/kp49_compat.h
 *
 * 依据（全部为本项目已实测的硬口径）：
 *   - docs/SUKISU_PORT_4.9_STATUS_2026-11-01.md（KSU 4.9 移植账本）
 *   - kbuild/ksu/ksu_49_compat.h（KSU 已验证的兼容宏）
 *   - docs/KPATCH_LKM_4.9_BUILD_ESTIMATE_2026-11-06.md §5（6 大运行期硬伤）
 *
 * ★前提：编译用的 kbuild/linux-4.9.82 树已由 KSU 移植改过
 *   （__ksu_pad_head[304] / __ksu_pad_end[48] / THREAD_INFO_IN_TASK 垫片），
 *   所以 struct task_struct 布局与设备一致，本头不再重复 padding。
 */
#ifndef _KP49_COMPAT_H
#define _KP49_COMPAT_H

#include <linux/version.h>
#if LINUX_VERSION_CODE >= KERNEL_VERSION(4, 17, 0)
#error "kp49_compat.h must only be used with Linux < 4.17 (this device is 4.9.82)"
#endif

#include <linux/types.h>
#include <linux/compiler.h>
#include <linux/err.h>
#include <linux/errno.h>
#include <linux/fs.h>
#include <linux/slab.h>
#include <linux/vmalloc.h>
#include <linux/sched.h>
#include <linux/pid.h>
#include <linux/kallsyms.h>
#include <linux/string.h>
#include <linux/uaccess.h>
#include <linux/bitops.h>
#include <linux/mm.h>
#include <linux/ptrace.h>
#include <asm/ptrace.h>
#include <asm/memory.h>

/* ── 1. 5.x 才有、4.9 没有的声明/伪关键字 ───────────────────────────── */
#ifndef MODULE_IMPORT_NS
#define MODULE_IMPORT_NS(ns) /* 4.9 没有内核符号命名空间 */
#endif
#ifndef __nocfi
#define __nocfi
#endif
#ifndef fallthrough
#define fallthrough ((void)0)
#endif
#ifndef __ro_after_init
#define __ro_after_init
#endif

/* ── 2. 4.11+ 五级页表：4.9 arm64 只有 pgd→pud→pmd→pte，折掉 p4d 层 ──
 * 语义：p4d 恒等于 pgd，"跳过一层" 与 4.9 页表遍历等价。
 * patch_memory.c 在 4.9 下走条件分支（直接 probe_kernel_write），不用这条路径。
 */
#if LINUX_VERSION_CODE < KERNEL_VERSION(4, 11, 0)
#ifndef p4d_t
#define p4d_t pgd_t
#define p4d_offset(pgd, addr) (pgd)
#define p4d_none(x) pgd_none(x)
#define p4d_bad(x) pgd_bad(x)
#endif
#endif

/* ── 3. 4.9 的页表/缓存辅助名 ───────────────────────────────────────── */
#ifndef __pte_to_phys
#define __pte_to_phys(pte) (pte_val(pte) & PHYS_MASK)
#endif
#ifndef __flush_icache_range
#define __flush_icache_range(start, end) flush_icache_range((start), (end))
#endif
#ifndef PTE_GP              /* BTI / armv8.5，本机 Cortex-A53 不存在 */
#define PTE_GP 0UL
#endif

/* ── 4. copy_to_kernel_nofault（4.12+）→ probe_kernel_write ───────────── */
#ifndef copy_to_kernel_nofault
#define copy_to_kernel_nofault(dst, src, n) probe_kernel_write((dst), (src), (n))
#endif
#ifndef copy_from_user_nofault
#define copy_from_user_nofault(dst, src, n) probe_kernel_read((dst), (src), (n))
#endif
#ifndef strncpy_from_user_nofault
static inline long kp49_strncpy_from_user_nofault(char *dst, const void __user *src, long count)
{
    long ret = strncpy_from_user(dst, src, count);
    return ret < 0 ? ret : ret;
}
#define strncpy_from_user_nofault kp49_strncpy_from_user_nofault
#endif

/* ── 5. ★kvzalloc（4.12+）：真实实现，带 vmalloc 回退 ──────────────────
 * 静态试编时曾用 kzalloc 直接顶替，但 manager 读 APK 可达 ~1MB，
 * 4.9 的 kmalloc 对这种尺寸会失败 ⇒ 正式实现必须回退到 vzalloc。
 */
static inline void *kp49_kvzalloc(size_t sz, gfp_t gfp)
{
    void *p = kzalloc(sz, gfp | __GFP_NOWARN);
    if (p)
        return p;
    p = vzalloc(sz);
    return p;
}
/* ★4.9 已自带 kvfree()（mm/util.c，内部用 is_vmalloc_addr 判断 kfree/vfree）。
 * 千万不要 #define kvfree：force-include 会把它在内核头文件里的函数声明
 * 也一起宏展开，产生 "expected declaration specifiers or '...' before '(' token"。
 * 所以这里只补 kvzalloc，释放统一交给内核的 kvfree。 */
#define kvzalloc(sz, gfp) kp49_kvzalloc((sz), (gfp))

/* ── 6. ★★kernel_read / kernel_write：4.9 与 5.x 签名不同 ───────────────
 * 4.9: int  kernel_read (struct file *, loff_t pos, char *buf, unsigned long count);
 *      ssize_t kernel_write(struct file *, const char *buf, size_t count, loff_t pos);
 *      —— pos 按值传入且**不会推进**。
 * 5.x: kernel_read(file, buf, len, loff_t *pos) / kernel_write(file, buf, len, loff_t *pos)
 *
 * KP LKM 有 4 处按 5.x 写法调用（manager.c:88、apk_sign.c:62、
 * kpm/module.c:919、sucompat.c:199）。若直接编译，-Wno-int-conversion 会
 * 让指针被当成 offset、长度被当成指针 ⇒ 静默读 0 字节 / 越界 / 崩。
 *
 * 手法：先在宏定义**之前**用原函数定义 impl，再定义宏覆盖所有调用点。
 */
static inline int kp49___kernel_read_real(struct file *f, loff_t pos, char *buf,
                                          unsigned long count)
{
    return kernel_read(f, pos, buf, count);
}
static inline ssize_t kp49___kernel_write_real(struct file *f, const char *buf,
                                               size_t count, loff_t pos)
{
    return kernel_write(f, buf, count, pos);
}
#define kernel_read(f, buf, len, ppos)                                        \
    ({                                                                        \
        int __r = kp49___kernel_read_real((f), (loff_t)(*(ppos)), (char *)(buf), \
                                          (unsigned long)(len));              \
        if (__r > 0)                                                          \
            *(ppos) += __r;                                                   \
        __r;                                                                  \
    })
#define kernel_write(f, buf, len, ppos)                                       \
    ({                                                                        \
        ssize_t __w = kp49___kernel_write_real((f), (const char *)(buf),       \
                                               (size_t)(len), (loff_t)(*(ppos))); \
        if (__w > 0)                                                          \
            *(ppos) += __w;                                                   \
        __w;                                                                  \
    })

/* ── 7. ★find_get_task_by_vpid（5.x 带 refcount）→ 4.9 + get_task_struct
 * accctl.c 的 kp_task_su() 末尾有 put_task_struct()，只映射到
 * find_task_by_vpid() 会让引用计数失衡 ⇒ 必须补一次 get。
 */
static inline struct task_struct *kp49_find_get_task_by_vpid(pid_t nr)
{
    struct task_struct *t;
    struct pid *p;

    /* ★4.9 的 find_task_by_vpid **没有导出**（nm -u 会留下 unresolved）。
     * 改用标准且已导出的等价组合：find_vpid(EXPORT_SYMBOL_GPL) + pid_task(EXPORT_SYMBOL)。
     * 本模块 MODULE_LICENSE("GPL")，GPL 符号可解析。 */
    rcu_read_lock();
    p = find_vpid(nr);
    t = p ? pid_task(p, PIDTYPE_PID) : NULL;
    if (t)
        get_task_struct(t);
    rcu_read_unlock();
    return t;
}
#define find_get_task_by_vpid(pid) kp49_find_get_task_by_vpid((pid))

/* ── 8. ★4.9 syscall ABI：sys_call_table 表项是标准 6 参，不是 pt_regs ──
 * 证据：账本第 2 条 + boot/kdis.txt 的 el0_svc
 *   `ldr x16,[x27,x26,lsl #3]; blr x16`，blr 前 x0–x7 未改动。
 * infra/syscall_table.h 里用 #if 切 kp_syscall_fn_t 定义；
 * 两个 handler（nr=45 supercall / nr=221 execve）在各自 .c 里用
 * #if LINUX_VERSION_CODE < 4.17 提供 6 参版本。
 *
 * 为让 sucompat_hook.c 内部既有 `regs->regs[i]` 逻辑原样复用，提供
 * 一个由 6 个标量构造局部 pt_regs 的辅助宏（SP/PC 不参与这些逻辑）。
 */
#define KP49_REGS_FROM_ARGS(r, a0, a1, a2, a3, a4, a5)                       \
    do {                                                                      \
        memset(&(r), 0, sizeof(r));                                           \
        (r).regs[0] = (unsigned long)(a0);                                   \
        (r).regs[1] = (unsigned long)(a1);                                   \
        (r).regs[2] = (unsigned long)(a2);                                   \
        (r).regs[3] = (unsigned long)(a3);                                   \
        (r).regs[4] = (unsigned long)(a4);                                   \
        (r).regs[5] = (unsigned long)(a5);                                   \
    } while (0)

/* 调用被保存的原 syscall：4.9 下必须把 6 个标量原样透传 */
#define KP49_CALL_ORIG(fn, r)                                                \
    ((fn)((r).regs[0], (r).regs[1], (r).regs[2],                            \
          (r).regs[3], (r).regs[4], (r).regs[5]))

/* ── 8b.（已移除）copy_to_user_stack ────────────────────────────────────
 * 2026-11-06 实测否决：往调用方用户栈写字符串会压坏 execve 时刻的
 * argv/envp 指针数组（留 128 字节余量也不够），导致所有 exec 形态 SIGSEGV。
 * 路径重定向现由 sucompat_hook.c:kp_after_getname_flags() 用内核
 * getname_kernel() 分配新的 struct filename 完成，完全不碰用户内存。
 */

/* ── 8c. 4.9 取真实用户 sp（★2026-11-06 关键修复）───────────────────────
 *
 * 症状：管理器「超级用户」页永远转圈，libsu 报
 *   java.io.IOException: Created process is not a shell
 * 链路：管理器 exec /system/bin/truncate <key> -Z u:r:magisk:s0
 *   → execve 钩子命中、提权成功
 *   → 但 sucompat 无法把 filename 改成 /system/bin/sh（见下）
 *   → 真正执行了 toybox truncate，argv[0] 又被改成 "sh"
 *   → toybox 报 "Unknown command sh" rc=127
 *   → sh 从未启动，libsu 判定 not a shell，无限重试 ⇒ UI 转圈
 *
 * 根因：改 filename 必须往用户栈写字符串，而 4.9 上拿不到用户 sp。
 *   - regs->sp：KP49_REGS_FROM_ARGS 只填 regs[0..5]，sp 字段恒 0
 *   - current_user_stack_pointer()：4.9 实现是 task_pt_regs(current)->sp，
 *     而 task_pt_regs 依赖 task->stack 偏移（THREAD_INFO_IN_TASK 下 +0x18，
 *     我们在编译期算成 +0x28）⇒ 读到的是 ptrace 字段，当栈指针用必 oops
 *     （KSU 账本 2026-11-02 实测踩过；本机 KP 侧同样拿到 sp=0）
 *
 * 正解（照搬 kbuild/ksu/ksu_49_compat.h §20，KSU 已在设备上验证）：
 *   pt_regs 永远位于内核栈顶端，regs = stack_base + THREAD_SIZE - 16 - sizeof(pt_regs)。
 *   只要还在这套内核栈上（syscall/中断回调里必然如此），该式恒成立，
 *   与 struct task_struct 布局完全无关。
 *
 * 注意：只用来**读调用方的用户 sp**（用户栈），不做任何内核栈写入。
 */
static inline struct pt_regs *kp49_pt_regs(void)
{
	unsigned long sp;
	__asm__ __volatile__("mov %0, sp" : "=r"(sp));
	return (struct pt_regs *)((sp & ~(THREAD_SIZE - 1UL)) + THREAD_SIZE
				  - 16 - sizeof(struct pt_regs));
}

/* 用户态栈指针：pt_regs->sp 保存的正是陷入内核那一刻的用户 sp */
static inline unsigned long kp49_user_sp(void)
{
	return kp49_pt_regs()->sp;
}

/* 把字符串压到调用方用户栈上（模仿 KSU userspace_stack_buffer）。
 * 返回用户态指针；失败返回 NULL。
 * ★ 只在 execve/execveat 的 before-hook 里用：那一刻用户栈顶以下
 *   确实是可写的栈空间，且 execve 尚未替换地址空间。 */
static inline void __user *kp49_user_stack_buffer(const void *data, unsigned long len)
{
	unsigned long sp = kp49_user_sp();
	char __user *p;

	if (!sp || len == 0 || len > 4096)
		return NULL;
	/* ALIGN_DOWN 到 16 字节，给 red zone 留余量 */
	p = (char __user *)((sp - len - 16) & ~15UL);
	if (copy_to_user(p, data, len))
		return NULL;
	return p;
}

/* 字符串版：直接把字面量/变量压到用户栈（含结尾 NUL） */
#define KP49_USER_STACK_BUFFER(s, len) kp49_user_stack_buffer((s), (len))

/* ── 9. 4.9 arm64 的线性映射别名（替代 init_mm 页表遍历）──────────────── * KSU 账本 10:40 实测：走 init_mm 页表时 mm_struct 808 vs 设备 832，
 * 8 字节会写到别的物理页 ⇒ 全系统 exec ENOSYS。
 * 正解：phys = va - kimage_voffset（4.9 memory.h 已导出该符号）。
 */
#ifndef __virt_to_kimg
#define KP49_PHYS_FROM_VIRT(va) ((unsigned long)(va) - kimage_voffset)
#else
#define KP49_PHYS_FROM_VIRT(va) __virt_to_kimg((unsigned long)(va))
#endif

/* ── 10. 4.9 没有 linux/bits.h、linux/sched/task.h、execmem.h ───────────
 * 前两个由 compat_4_9/compat/ 下的同名占位头提供（-I 指向该目录）；
 * execmem.h 只在 >=6.11 分支被 include，4.9 不会走到，无需占位。
 */
#ifndef thread_pid
/* kpm/ 在 4.9 构建里被 Kbuild 裁掉；若个别对象仍引用，映射到 pids 仅供编译，
 * 不做运行期语义承诺（KPM 相关 supercall 由 stub 返回 -ENOSYS）。 */
#define thread_pid pids
#endif

#endif /* _KP49_COMPAT_H */
