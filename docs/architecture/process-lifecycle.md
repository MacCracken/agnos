# Process lifecycle — end, stop, continue, reap (1.57.7, S7)

A parent can **end** (`kill 9`), **stop** (`kill 19`) and **continue** (`kill 18`) its child, and with
`KILL_TREE` (`sig | 0x100`) every epoch-validated descendant. Every death — `exit`#0, a ring-3 fault, a kill — runs
ONE chain, and an orphan reaps itself. Issue: `docs/development/issues/archived/2026-09-23-parent-cannot-end-stop-or-continue-a-child.md`.
ABI: `docs/development/agnos-userland-abi.md` rows #0/#3/#4/#16/#18/#37/#43/#96/#99 and §4.9.

⭐ **1.58.0 — a process may have several threads** ([`threads.md`](threads.md) invariant 3). Everything below still describes
one slot. A kill, a stop and a continue are applied to every thread of the process, each at its own boundary; `proc_end`
stands in front of `proc_death`, and for a multi-threaded process the last thread out runs it for the leader. A leader whose
own thread ended first waits in state 4 with its death not done.

## States (`proc_table + 8`)

| value | meaning | picked by `sched_next` | reusable |
|---|---|---|---|
| 0 | dead: reaped/free, OR exited-unreaped (a zombie; `#99` reports it as **7**) | no | only via `proc_slot_reusable` + `on_cpu == -1` |
| 1 / 2 / 3 | ready / running / claiming (birth) | 1 only | no |
| 4 | DYING — claimed by a remote killer, or an orphan reaping itself | no | no |
| 5 | STOPPED | no (keep-current keeps only 2) | no |
| 6 | BLOCKED (a kernel wait) | no | no |

Lifecycle state is five pid-indexed arrays in `proc.cyr` (`proc_kill_pending`, `proc_stop_pending` 0/1 direct/2
tree, `proc_term_sig`, `proc_ppid_epoch`, `proc_death_done`), scrubbed at `proc_alloc_slot`, written under
`sched_lock` (the scrub of a CLAIMING slot is the one exception). Every transition decision is a pure table
(`lc_kill_action`, `lc_stop_action`, `lc_tick_action`, `lc_park_action`, `lc_birth_action`, `lc_orphan`,
`lc_parent_live`) that ktest's `[lifecycle]` section drives row by row.

## Identity: the parent is an INCARNATION

`(ppid, ppid_epoch)` names the parent incarnation recorded at birth (`proc_create_user`, `sys_fork`). Every child
test goes through `proc_is_child_of` — authority (`sig_auth_ok` / `reap_auth_ok`), wait-any, the death chain's
zombie scan, `desc_walk` (KILL_TREE and `chan_auth`'s PTY-descendant rule). A recycled parent slot inherits none of
its predecessor's children: with SIGKILL that would be kill authority over a stranger. Authority stays child-only
(D4); KILL_TREE adds descendants-only REACH; no process-group or session reach. A dead-but-unreaped intermediate
still links; a reaped one does not (its orphans are unreachable from the old root — no reparenting, 1.57.8 roadmap).
**Recycle window** (1.57.7 ENDFIX, S7-R1): `proc_alloc_slot` bumps `proc_epoch` and scrubs `proc_death_done` INSIDE
its proctab hold, right after the CLAIMING (3) store, so a dying orphan's final hold (which takes proctab) sees
either `done == 1` or a new epoch — never the dead parent "alive"; `lc_parent_live` also refuses a CLAIMING parent
(ktest T-L12).

## The four boundaries (a kill takes effect at the first)

- **(A) CLAIM** — in the killer's own syscall (`proc_signal_deliver` → `lifecycle_after_unlock`), when the target is
  READY or STOPPED, `on_cpu == -1`, unpinned and was saved from ring 3 (`proc_cs == 0x23`): state 4, then
  `proc_death` from the killer's context.
- **(B) TICK** — `proc_tick_lifecycle` in `timer_handler`, every CPU, between `preempt_enable` and
  `do_context_switch`, for a CPL3-interrupted unpinned current (INV-L2). It also parks a pending stop (1→5 via=tick).
- **(C) B1** — `syscall_handler`'s single exit calls `proc_b1_check(me)`: 3 loads when nothing is pending; a kill
  ends the process there, a stop parks it there with the syscall's result kept on its own kernel stack.
- **(D) WAIT** — a BLOCKED target is interrupted (`wq_interrupt_locked` → `WR_SIGNAL`); the wait's signal point
  (`wq_signal_point` → `lifecycle_park_or_abort`) ABORTs to B1 (a kill) or PARKs in place (a stop) and, after a
  continue, re-arms with the SAME absolute deadline.

Pinned processes (kmain's `kernel_run_child` children — `/bin/agnsh`) are never claimed and never act at the tick:
they end at B1 or a wait interrupt. `/bin/agnsh` is unstoppable (kmain waits on it).

## Invariants

- **INV-L1 — no remote teardown of a kernel continuation.** A process is made 0/4 from another context only by a
  CLAIM, and a claim requires `proc_cs == 0x23`, `on_cpu == -1` and unpinned: no kernel frame of it exists anywhere,
  and INV-11 (`sched_frame_iretq` clears `on_cpu` only after the CPU left its stack and CR3) says no CPU has its CR3.
  Every other death is the process's own (exit, B1, a fault, its own tick). Tripwire: a claim whose `proc_cs` is not
  0x23 latches `lifecycle: claimed a kernel continuation` (denied by every smoke).
- **INV-L2 — the lifecycle tick path acts only on a CPL3-interrupted frame.** A CPU interrupted in ring 3 holds no
  kernel lock, so the death chain may take, from the timer ISR, locks the `smp.cyr` banner otherwise calls non-ISR
  (proctab, flock, `slot_lock` for the shm slots since 1.58.0, console if a callee kprints, and pmm through one release — `shm_release_pid` →
  `shm_free` → `pmm_free_2mb` for a pmm-backed shm slot, a short bitmap hold). The display hand-back runs in the ISR
  (`gpu_release_pid_isr` drops ownership at once) but its disk spill + kprint are deferred to the next B1
  (`klug_spill_owed`). TLB shootdowns there are IF=0 with a bounded ack wait (the fault path's shape).
  ⭐ **1.57.13 (design k.132 (3)): the tick path takes NO `fs_lock` and NO heap lock, and reaps nothing** (pmm only
  through the shm release above — a callee walk of every tick-path release, 1.57.13 review). An orphan's reap and the
  reap of each zombie child the dying process leaves free fd tables under `fs_lock` and address spaces under heap/pmm,
  and `fs_lock` is held for whole ZFS commits (up to seconds); the ISR used to SPIN on it with the timer vector in
  service (that CPU took no tick until the commit ended). Now a tick death publishes each such pid DYING (4) in its
  final hold and sets its bit in `proc_orphan_owed`; the reap runs in PROCESS context — `proc_orphan_owed_run` from
  the next B1 of any process (`proc_b1`) or the next idle step of any CPU (`sched_idle_step`, entered at IF=1) — as the
  same remote reap a claimer runs (the fd table, the off-CPU fence, the address space, the publish), then its
  `orphan … reaped` line and the pipe class wake. The drain **takes `fs_lock` with `fs_spin_trylock` or does nothing**
  (a later B1 / idle step retries): no B1 and no idle CPU ever waits out someone else's commit for it. It runs
  **non-preemptibly from the claim to the last publish** — the claim clears the bits, so a drain switched out midway
  (the idle is switchable at preempt 0) would strand the claimed pids. While the reap is owed, a DYING slot whose
  death is done (`lc_done`) is NOT a pipe end (`pipe_ends_open`): EOF / EPIPE stay visible, as for a state-0 zombie.
  Nor is it LIVE to any other liveness test (the 1.57.13 merge; `proc.cyr` `lc_dying_done`, one definition): the
  console's line owner and `console_mode`#110 holder (`kbd_line_owner_live_locked`, `kbd_mode_now`) and SIGWINCH's
  watchers (`console_winch_post`). Its per-pid releases — the line, the mode, sockets, shm — already ran at the tick
  (`proc_death_release` runs in the ISR; only the reap is owed); the helper is the backstop a missed clear relies on.
  The ZFS commit a tick death owes (`zfs_wp_owed_run`) takes `fs_lock` the same way. Prior art: Linux runs `do_exit`
  in process context on the way back to user mode and drops a dead task's mm in the next task's `finish_task_switch`
  (the idle task included); FreeBSD exits from `ast()`. Gate: `kstack-smoke`'s `kstack: tick orphan OK` (-smp 4),
  which also checks the pipe ends and both runners' refusal of a held `fs_lock`.
- **A RING-3 FAULT's death owes the same REAPS (1.57.14, the 1.57.13 carry).** `fault_kill_current` runs the death
  chain in the #DE/#UD/#GP/#PF exception handler — IF=0 on the faulting process's own kernel stack, no vector in
  service — and until 1.57.14 it freed its zombie children's and its own orphan fd tables there under `fs_lock`; a ZFS
  commit on another CPU (k.126) held that CPU at IF=0, no tick, until the commit ended. One predicate decides the reaps
  for both handler deaths — `syscall.cyr` `proc_death_in_handler(via)`: 1 for `via=tick`, and for `via=fault` once the
  scheduler runs (before it, the boot's `exec_and_wait` child: nothing else can hold `fs_lock`, and the owed reap's
  off-CPU fence is the scheduler's to open, so that fault reaps in place as before). Such a death OWES its reaps
  (`proc_orphan_owed`). ⛔ **The predicate keys the reaps only.** A fault death's ZFS exit commit and covered-console
  spill run in its handler before the publish, as exit#0's run in its syscall (same context class: IF=0, own stack, no
  vector in service, no lock held) — keyed on `via=tick` alone: a fault death is durable at exit (ABI § 3.6 `write`#1,
  design D1), and the spill (an ext2 write — under `fs_lock` since the 1.57.14 merge, taken only for a process that owned
  the scanout) is the crash evidence it exists for. `zfs_release_pid` takes
  `fs_lock` only for a dying table that holds a ZFS file fd (a lock-free look on every path, 1.57.14 — it used to take
  it for every death while a pool was imported); the look is on the fd's type, because `zfs_commit` clears
  `zfs_wp_ref` before it commits under the lock. ⛔ **A DYING (4) current whose death is done is never refused its
  leave for its CR3** — whoever made it 4: (1) the fault-killed orphan itself, and (2) a ZOMBIE still in its exit tail
  (its exit#0 or fault published it, it has not left its CPU) that its parent's tick or fault death flipped 0 → 4 in
  the parent's final hold. Its CPU is still on the slot's stack and CR3 when another CPU's B1 / idle step can claim
  the owed bit and run `proc_reap_orphan_space`, which rewrites the slot's CR3 cell to 0x1000 and spins in the off-CPU
  fence; `sched_exit_tail`'s switch is a CPL0 frame, so `sched_cpl0_switch_ok` treats a DYING-done current like a dead
  (0) one — "live != slot" would otherwise refuse every switch and the two CPUs would wait on each other forever. Way
  (2) shipped in 1.57.13 under a tick parent (state 0 was the only exemption); the tick-killed process itself never
  meets it (its frame is CPL3). Every other death runs in process context — exit#0 (`via=none`, the syscall), a kill
  at B1 (`via=b1`, the syscall exit; a wait's ABORT reaches it), a claim (`via=claim`: kill#16 / execwait#37's publish
  and abort, the claimer's syscall) — and reaps in place as before; #DF and every other CPL0 exception halt. Prior
  art: Linux never runs `do_exit` in a fault handler (a user fault posts the signal, `force_sig_fault`, and the task
  exits from `exit_to_user_mode_loop`, its mm and stack dropped by the next task in `finish_task_switch`); FreeBSD's
  `trap()` posts it (`trapsignal`) and the thread exits from `ast()` / `userret()`. Gate: `kstack-smoke`'s
  `kstack: fault orphan OK` (-smp 4): kmain holds `fs_lock` while O's child Z faults and is HELD in its exit tail as a
  zombie (`sched.cyr` `kst_note_exit_tail`), then the ORPHAN O faults (`ud2`, exit 134) with a pool reading as
  imported and its CR3 cell detached in the race window (`kst_note_fault_death`), then Z's cell is detached and Z let
  go: O's CPU keeps ticking, O and Z both leave their CPUs, both reaps are owed, then reaped after the release.
  Negatives N-FAULT / N-FREAP (the deferral removed, whole or reaps only) and N-ZLOOK (`zfs_release_pid`'s look
  removed): `ticks_in_hold=0`; N-FLEAVE (the DYING-done switch test removed): `left=0 zleft=0`.
- **Every transition INTO 5 re-checks the pending kill and the parent's liveness under the lock** and refuses when
  set / gone (a process about to die is never parked; a stopped process whose parent is gone would have no
  authority left that could continue it — D-33). A dying parent continues its stopped children.
- **A dying process creates no children; a tree-stopped one creates stop-pending children** (`proc_birth_check`,
  under `sched_lock` after the child's ppid/epoch stores) — a spawning agent cannot outrun a tree kill or stop.
- **Stoppability**: a user process whose parent waits on it in the foreground (`proc_fgwait[ppid] == t + 1`) cannot
  be stopped; a tree stop skips it and returns −2.
- **Every signal point runs with `preempt_count == 0`**; a violation latches `lifecycle: signal point with preempt
  held` and never spins (a wait unwinds to B1, which parks with preempt 0).

## The one death chain (`syscall.cyr`)

`proc_death(pid, code, sig, via)` = `proc_death_release` (exit code + term sig; flock, snd, shm, chan, the scanout,
tcp, udp, the keyboard line, the raw-disk arm **if this process armed it**, spawn arms, its fg cell) → one trace
line for a death by signal → `proc_death_finish`. **Review rule: no other function calls a `*_release_pid`.** The
chain contains no wait.

`proc_death_finish` REAPS BEFORE IT PUBLISHES (D-31): while the dying process still stands as 2/4 (not reusable) it
reaps its zombies; the final scan-and-publish is ONE hold of `proctab_lock` (outer) + `sched_lock` (inner), so a
child dying concurrently either is in the scan or sees `proc_death_done[parent] == 1` / state 0 and is an orphan
(D-32). A zombie for a live parent (or kmain's fg child) publishes state 0 + SIGCHLD + `wq_wake(WK_CHILD|pp)`; an
ORPHAN publishes 4, frees its own fd table and address space (`proc_reap_orphan` — self: `cr3_load(0x1000)` first,
never the reap fence's self-owned path), then publishes dead AND reaped in one proctab hold. ⭐ 1.57.13: a TICK death
(`via=tick`) does neither reap in the ISR — its zombies become DYING (4) in the final hold instead of being reaped
before it, and its own orphan reap is skipped; both are owed (`proc_orphan_owed`, INV-L2 above) and reaped remotely
by the next syscall exit or idle step; ⭐ 1.57.14: a FAULT death (`via=fault`, once the scheduler runs) the same
(`proc_death_in_handler`, above — the reaps only: its ZFS exit commit and console spill stay before its publish). A
zombie reaped that way prints an `orphan … reaped` line (it is one: its parent is dying and nobody will read its
status). The reuse tripwire in
`proc_slot_reusable` (`proc: orphan zombie recycled unreaped`, denied) fires if an orphan slot with a live address
space is ever handed out again — the D-29 leak (≈ 6 MB per orphan) this closes. kmain's own children (ppid 0) are
never orphans: kmain reaps them through `fgwait`.

## Locks, IRQs, preempt

`sched_lock` stays the innermost IF=0 leaf: state tests, pending stores, the claim/stop/cont transitions,
`wq_interrupt_locked`, the tree walk (≤ 16×16 pure loads), the finish publish — no klug, no release, no kick under
it. Every S7 acquirer brackets with `kbd_irq_save`. `klug_lock_word` (smp.cyr) serializes every klug append: a leaf
below everything, IRQ-saved, BOUNDED (1,000,000 pause iterations, then lock-free with `klug_lock_timeouts`
counted — a fault inside a copy must not turn the post-mortem into a hang). Signal bits are set with `atomic_or64`
and cleared (signalfd) with `atomic_and64`.

## Trace format (klug only — the smoke's oracle; S8 relies on it)

```
lifecycle: #<seq> kill pid=0x<p> sig=0x<s> via=<claim|tick|b1>
lifecycle: #<seq> stop pid=0x<p> via=<claim|tick|b1|wait>
lifecycle: #<seq> cont pid=0x<p> via=<sig|orphan>
lifecycle: #<seq> orphan pid=0x<p> reaped
```
One klug_lock hold per line, `seq` taken in the same hold, a `\n` first when the ring does not end at a line
boundary. exit#0 and fault deaths emit no line.

## Limits and risks

- A stopped keyboard reader KEEPS the keyboard line until SIGCONT or death (a stopped reader keeps its terminal).
- A kill of a READY target whose `on_cpu` is still set is pending, not claimed, and dies ≤ one slice later.
- The tick-path death runs the chain in the timer ISR on the dying process's RSP0 stack before EOI; its residency
  was not measured in 1.57.7 (lean mode). Since 1.57.13 the reaps (orphan, zombie children) are owed to process
  context, so an owed slot stays DYING until the next syscall exit or idle step of any CPU that wins `fs_lock` by
  trylock — while every CPU runs ring-3 code that never syscalls, an owed orphan's memory and its slot wait (no waiter
  needs them: nobody reads an orphan's status, and its pipe ends stopped counting at its final hold).
- ⚠ **Accepted limit (1.57.14 review): the owed reaps have no progress bound but "some CPU makes a syscall or
  idles".** Since 1.57.14 that covers every post-scheduler RING-3 FAULT of an orphan or of a process with zombie
  children, not only the rarer tick kill (a kill landing on a CPL3 tick, or the CPU cap): on a box whose every CPU runs
  syscall-free ring-3 work, each such death holds its slot (one of 16), its address space (≈ 6 MB) and its zombies'
  slots DYING until one of them syscalls or idles. `fs_lock`'s trylock is not the risk (every syscall exit on every CPU
  retries while a bit is set). Linux bounds it in the switch path (`finish_task_switch` drops the dead mm on the next
  switch, any task); here every switch runs inside the 0xE0 / timer ISR at IF=0, where k.132 (3) keeps `fs_lock` and
  the reaps out. A bound needs a process context that ring-3 spinners cannot starve — a reaper kthread
  (a permanent proc slot and one of the 4 kthread stacks) or a post-EOI return-to-user hook on the tick — an operator
  decision, not taken in this repair minor.
- A post-scheduler ppid-0 child that kmain does not fg-wait leaks as before (none exists in production).
- New iron-only surfaces (built and gated, NOT burned): the tick-path death, the B1 park (`int 0xE0` from the
  syscall exit), the self-reap's CR3 hand-back, the ISR display hand-back; since 1.57.14 the fault death's owed reaps
  and the DYING-done CPL0 leave (the faulted orphan's, and a flipped zombie's from its exit tail).

## Resource limits

1.57.7 (S8). Ring-3 contract: `spawn_limits`#107 and the #3/#4/#27/#37/#43/#96/#99 rows + §4.8 (−7) of
[`../development/agnos-userland-abi.md`](../development/agnos-userland-abi.md). Gate: `lifecycle-smoke.sh` (the S8
phases, HIGH last) and ktest `[limits]` K1–K5.

**Storage.** Parallel pid-indexed arrays in proc.cyr's shared region (the 176 B `struct Process` stride is frozen):
`proc_mem_cap` / `proc_cpu_cap` (the process's own effective caps, 4 KiB pages / 100 Hz ticks, 0 = none) and
`proc_arm_mem` / `proc_arm_cpu` (the one-shot arm for its NEXT child). No lock — the S2 arm argument: a pid's arm
cells are written only by its own #107, its own syscall exit, `proc_alloc_slot` (slot dead) and the death chain; its
cap and high-arena cursor cells only while the slot is CLAIMING (`proc_alloc_slot`, `proc_create_user`, `sys_fork`).

**The arm lifecycle — exactly ONE consume site.** `syscall_handler` clears the caller's arm (`lim_arm_clear(sh_me)`)
after the dispatch of every `#3`/`#37`/`#43`, before B1 — success, failure and refusal alike. Resets (not consumes)
happen at slot recycle (`proc_alloc_slot`, under S2's caller-slot guard), at the bootstrap (`spawn_arms_reset_all`)
and in `proc_death_release`. In-kernel `ksyscall(3/37/43)` bypasses the site; inert, because pid 0 never arms.

**Placement and inheritance.** `proc_create_user` reads the creator's `lim_eff(own cap, arm)` FIRST (P is current at
load in #3/#37/#43; kmain has no caps and never arms, so nothing that existed before 1.57.7 is capped) and stores it
after the birth check. `lim_eff` returns the arm only when it is lower: an arm can never raise. `sys_fork` copies the
caps (never the arm) and the high-arena cursor; a fork child starts at 0 ticks.

**Invariant — for every capped process, footprint ≤ `proc_mem_cap` at all times.** The footprint is COMPUTED, never
accounted (`proc_user_pages_cr3`: 512 × the present+user 2 MB PDEs of the low PD[0..510] and every present+user
PDPT[128..511] PD — the walk `proc_free_address_space` tears down; `#99`'s RSS is the same number), so munmap credits
back by itself and nothing can drift. Three mechanisms keep the invariant: (1) the loaders' pre-pass refuses an image
of (distinct PT_LOAD pages + 1 stack page) × 512 over the child's cap before allocating anything (#43 −7, #3/#37 −1);
(2) `sys_mmap` refuses (returns 0) a mapping that would pass the cap, before the free-RAM pre-count; (3) the
**no-overwrite rule**: `sys_mmap` never maps over a present PDE. Without (3) a leaked, uncounted frame escapes the cap.

**Why the no-overwrite rule was needed (fork).** The low mmap cursor is GLOBAL and `sys_munmap` rewinds it LIFO, while
fork copies every low page: P maps A at the top, forks C, munmaps A — the cursor rewinds onto a page still live in C,
and C's next mmap overwrote its own PDE (data clobbered, 2 MB leaked for good). A span with any present page is now
abandoned for the high arena. Likewise `proc_himmap_next` is per-INCARNATION: scrubbed at slot recycle and copied by
fork (an uncopied cursor started at the floor, on the child's copied high pages).

**Overlapping PT_LOADs are refused** (`elf_load_pages`, −5 / −1): the mapping loop stores each page's PDE blindly, so two
segments in one 2 MB page orphaned the first frame (2 MB per spawn, reachable from ring 3 with a crafted ELF). Mapping
the page once with the union of permissions is excluded — text+data in one page would be W+X.

**The CPU cap — `lim_cpu_tick_head(tl_p)`** runs at the head of `proc_tick_lifecycle`, after its pid bounds checks and
before its kill/stop fast check, in its OWN `sched_spin_lock` section (non-reentrant xchg: nesting it inside the
body's section would deadlock the CPU in the timer ISR with IF=0). `timer_handler` has already charged this tick. At
`proc_ticks ≥ proc_cpu_cap` it marks `SIGXCPU` (`proc_kill_mark_locked`, first kill wins; state re-checked under the
lock). The body then kills at THIS tick when its guards hold (`via=tick`, wait status 280), else at B1 or the wait
signal point. Per-tick cost for an uncapped process: one load and one compare.

**Accounting limits (the ABI says so plainly).** Budgets are per process — each child, fork included, starts at 0
ticks, so a capped agent can hand work to a fresh child; 10 ms granularity, sampled; blocked, stopped and halted time
is not CPU time; kernel time is under-charged while a syscall runs IF=0 (pending ticks coalesce into one at SYSRET).
Charging is real time because S1b measures the 100 Hz reload against the PM timer on every CPU.

**The `#99` foreign-walk residual.** `proclist` walks other processes' tables without a lock; a concurrent reap can free
a table mid-walk. Every pointer the walk follows passes `ptw_pt_ok` (4 KB aligned, inside the page-table pool
`[0x400000, 0x10000000)`) before `pmm_kva_for_access`, so the worst case is a stale count, never a dereference
outside the pool.
