/* SPDX-License-Identifier: GPL-2.0-or-later */
/* 4.9 没有 linux/sched/task.h（5.x 才从 sched.h 拆出）。
 * KP LKM supercall/accctl.c 需要的所有声明在 4.9 都位于 linux/sched.h。 */
#ifndef _KP49_COMPAT_LINUX_SCHED_TASK_H
#define _KP49_COMPAT_LINUX_SCHED_TASK_H
#include <linux/sched.h>
#endif
