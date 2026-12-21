# Ring-3 threads: groups, the process lock, futex, the group death (invariants)

> **Last Updated**: 2026-12-21 (1.58.0, issue `2026-12-21-ring-3-has-no-threads-so-a-server-answers-one-client-at-a-time`).
>
> Code: [`kernel/core/thread.cyr`](../../kernel/core/thread.cyr) (everything below that has no other home) · the group cells
> and `proc_tg` / `proc_self` in [`kernel/core/proc.cyr`](../../kernel/core/proc.cyr) · `wq_sleep`, `proc_kill_locked` /
> `_stop_` / `_cont_`, `ep_sig_locked` in [`kernel/core/sched.cyr`](../../kernel/core/sched.cyr) · `kstack_ext_init` in
> [`kernel/core/vmm.cyr`](../../kernel/core/vmm.cyr) · the entry and exit steps in `syscall_handler`, `kstack_install` and
> `sys_fork` in [`kernel/arch/x86_64/syscall_hw.cyr`](../../kernel/arch/x86_64/syscall_hw.cyr) · `tlb_shootdown_mask` in `apic.cyr`.
> ABI: rows 117–120 and § 4.12 of [`agnos-userland-abi.md`](../development/agnos-userland-abi.md).
> Gate: `scripts/smoke/thread-ring3-smoke.sh` (`tests/thread/thrx.cyr`), `-smp 1` and `-smp 4`.

## The model

A thread is one more slot of the process table that shares its **leader's** address space. The leader is the slot the
process was born in, and its number is the pid everybody else sees. `proc_tg(slot)` maps a slot to its leader;
`proc_self()` is "which process am I" and `proc_current_get()` is "which slot am I". Code that keys something by pid has to
pick one of the two on purpose:

| Keyed by the process (`proc_self()`) | Keyed by the slot (`proc_current_get()`) |
|---|---|
| fd table, sockets, UDP listeners, channel claims, shm, snd, flock, the scanout, the raw-disk arm | kernel stack, saved registers, FP area, FS base |
| children (`ppid`), the `#37` foreground cell, wait status | the wait cell (key, deadline, reason), `a4` |
| cwd, memory cap, CPU cap **and the ticks charged against it**, the high-arena cursor | spawn arms (`#62`, `CH_ENDOW`, `#107`): arm and spawn are two calls of one thread |
| pending signals, `sigprocmask`#17 mask, `console_mode`#110 | the cooked keyboard line, an ICMP echo in flight |

`#99` lists processes: one record however many threads. A tid is not a pid: `kill`#16 and `waitpid`#4 refuse it.

| | Threads are | Shared by | A process ends when |
|---|---|---|---|
| **Linux** | `task_struct`s with one `tgid` | `clone(CLONE_VM \| CLONE_FILES \| CLONE_SIGHAND \| CLONE_THREAD)` | `do_group_exit` zaps the others; the leader waits as a zombie until the last is gone (`release_task`, `delay_group_leader`) |
| **FreeBSD** | `struct thread`s of a `struct proc` | the proc | `exit1` → `thread_single(SINGLE_EXIT)` |
| **seL4** | TCBs over one VSpace and CSpace | capabilities | the holder of the TCB caps decides |
| **agnos** | slots with one leader | `proc_tg` | the last thread out runs the death chain (below) |

## Room for them: 48 slots

`PROC_MAX` is 48 (16 through 1.57.20); processes and threads share it. Slots 0–15 have their kernel stacks in region 7.
Slots 16–47 have theirs in one more 2 MB region taken from the pmm at boot (`kstack_ext_init`), laid out the same way: 64 KB
each, the lowest 4 KB not present. If that region cannot be had the table stays at 16 and the boot says so. A per-slot mask is
one u64, so `PROC_MAX` may not pass 63.

## Invariant 1 — one thread of a process is in the kernel at a time

Every system call was written for a process that cannot run beside itself. **The process lock** (`tg_klock`) keeps that
true. A syscall of a multi-threaded process holds its process's lock from entry to exit, and gives it up whenever it leaves
the CPU: `wq_sleep`, a yield, a halt window, a stop. So another thread can change something under a syscall **only across a
sleep**, and every wait already re-derives its condition from the fd, the id or the key when it wakes.

- Prior art: FreeBSD's Giant and Linux 2.0's big kernel lock, both released by the sleeper. Here it is one per process, so two
  processes never contend, and a process that never made a thread never takes it (`thr_groups == 0` is one load).
- The calls in `thr_sc_lockfree` take no lock because they touch nothing threads share: `exit`, `getpid`, `pause`, the clocks,
  `sleep_ms`, the yields, `getrandom` and the four thread calls. ⛔ Adding a number there is a claim that its arm reads and
  writes no per-process state.
- ⛔ **A new wait must go through `wq_sleep`**, never `wq_sleep_raw`, and must not carry a pointer into per-process state
  across it. `ep_wait` keeps a pointer to its fd entry, so it re-checks that the entry is still an epoll instance.
- ⛔ **The waiter sets `tg_klock_w` after it arms.** The dropper clears the flag and then looks for waiters. Set first, the
  flag can be cleared by a scan that does not see the waiter yet, and the next drop wakes nobody: two threads in system calls
  lost one wake in a few thousand, each a hang (`HANDOFF`, mutant `flagfirst`).
- A waiter that was woken and beaten to the lock asks to be **handed** it (`tg_klock_w` = 2, Linux `MUTEX_FLAG_HANDOFF`), so a
  thread that does nothing but system calls cannot shut its siblings out.
- What it costs: two threads of one process do not run system calls in parallel. A thread inside a long file operation holds
  up its siblings' calls until it sleeps or returns. User code, and every blocked call, runs in parallel.

## Invariant 2 — a range a syscall is using stays mapped

The kernel copies through plain loads and stores, often under a spinlock, so it may not fault on user memory; until 1.58.0 a
checked range could not go away because nobody shared the address space. Now:

- `is_user_range` / `is_user_wr_range` **record** each range they accept for a thread of a multi-threaded process, until its
  syscall ends (`uref_*`, 8 per slot, then the last one grows).
- `munmap`#28 **refuses (-1)** a range that a sibling's syscall has recorded. Check-and-record and check-and-unmap are one
  hold of `uref_lock` each. Linux would unmap and let the sibling take EFAULT.
- The rest of the range's life is ordered: entries made not present, the CPUs running a sibling flushed
  (`tlb_shootdown_mask(tg_cpu_mask(leader))`), and only then the frames freed. A CPU that starts running a sibling later
  loads CR3 after the entries changed.
- ⚠ **The range stays mapped; its contents do not stay put.** A sibling can store to it at any moment. Read a value once
  into kernel memory, check that copy and use that copy.

`is_user_wr_range` also closed a hole older than threads: the check never asked whether the page is writable, and CR0.WP is
on, so `read(fd, address_of_my_own_code, n)` faulted in ring 0 and halted the machine.

## Invariant 3 — one death for the whole process

`exit`#0, a ring-3 fault, a kill and the CPU cap end the process, whichever thread they meet. `proc_end` is the one entry;
for a multi-threaded process it is `thr_end`:

1. The first death records the process's status, marks every other thread with a kill, and interrupts the blocked ones.
2. Each thread ends at its own boundary (process-lifecycle.md's four). It releases what the slot owns, puts its CPU on the
   kernel's own CR3, and **then** counts itself out under `sched_lock`. So when the count reaches 0 no CPU has the shared CR3.
3. The leader's slot waits in state 4 (DYING: not runnable, not reusable, no zombie to its parent) from its own thread's end
   until the last one's.
4. The last thread out runs `proc_death` for the leader. That chain works on tables keyed by pid, and a claimer already ran it
   for another process, so nothing in it had to change.

`thread_exit`#118 is step 2 for one thread, after it clears its tid word and wakes the joiners. The store and the end of the
thread's claim on user memory are one `uref_lock` hold: a joiner may unmap the stack the moment the word reads 0.
A first thread launched by the kernel itself is pinned to a CPU and normally never ends at the tick; one whose process is
ending does. The first thread may end first.
A stop, a continue and a kill reach every thread; `#99` shows the process once.

## Futex

`futex_key` = class | leader | address, so a word is private to its process. The waiter publishes BLOCKED under `sched_lock`
and then reads the word; the waker stores to the word and then takes `sched_lock` to look for waiters. Whichever comes second
sees the other. `wq_wake_n` wakes in arrival order (`proc_wait_seq`).

## Limits

- 48 slots for the whole machine, and each thread costs a 64 KB kernel stack that is reserved at boot either way.
- The signal mask is the process's, not the thread's. No signal has a default action here (D3), so the mask only decides what
  ends an `epoll_wait`.
- `#37` holds one foreground child per process: a second thread's `execwait` is refused (-1) while one is waiting. Use `#43`
  and `waitpid`. ⛔ That child is `#37`'s to reap: `waitpid`#4 in another thread answers -2 for it, however long it has been dead.
  Reaped from under the sleeping call, the slot could go to a stranger's process, which `#37` would then wait for, reap or kill.
- `fork`#96 copies the address space and the calling thread only, as POSIX says. A lock another thread held stays held in the
  child.
- `mmap`#27 works in 2 MB units, so a thread stack from it costs 2 MB. Carve several stacks out of one mapping.

## What the gate proves, and what it does not

Phases and their mutants (each red alone, source restored): `nodrop` (the lock kept across a sleep: everything after `FDS`
hangs), `nolock` (`CHURN` reads other threads' pipes and files), `flagfirst` (`HANDOFF`), `nouref` (`MUNMAP`), `notlb` (`TLB`,
57 of 60 rounds), `nofs` (`TLS`), `norecheck` (`PINGPONG`: 44 s for 5,000 rounds instead of 1), `nozap` (`EXIT`, `MAINEXIT`,
`FAULT`, `FORK`).

An independent review of the first version found eight more defects; `EPOLL`, `PING`, `EXECWAIT`, `ECHO` and the driver's own end
fail on the kernel it read. `JOINFREE` passes on it: that race is a few instructions wide.

⚠ **Not covered**, two rules that rest on their argument alone. The mutant that skips step 2's CR3 change passes every phase: a
CPU then sits on a dead address space for a few instructions of its exit tail, and no smoke hits that window. The mutant
without the handoff passes too: `HANDOFF` bounds a sibling's worst wait during a storm of system calls (3–10 ms measured,
200 ms allowed), and on the machines tried the woken thread won the race soon enough without it.
