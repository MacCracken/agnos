# 2026-11-09 — An epoll instance's watch list is never freed, so short-lived instances run the kernel heap dry

**Status:** ✅ **RESOLVED in agnos 1.57.20** (2026-12-11, as asked, all three steps). The last fd slot anywhere that names a
watch list frees it: `close`#6, the teardown of a dead process's table, and `ep_grow` for the list it leaves
(`kernel/core/vfs.cyr` `ep_list_put`, the pipe buffer's scan shared as `fd_heap_referenced`). An inherited instance keeps
working after its parent grew and closed its own. Gate: `epoll-smoke.sh` phase LIFE: 20,000 instances grown past 8 watches
and closed leave free RAM where it was (1.57.19: 43,520,000 bytes lost), and 50 rounds of a list two processes share; a
kernel that frees without the scan fails the second. The "Related" ask, a distinct `sock_recv`#49 answer for a reset
connection, was not done: an instance per check costs nothing now. Filed from taar (2026-11-09).
**Checked against:** agnos **aef48206** (1.57.19) and cyrius **6.7.18**, measured on the agnos **1.57.19** release
(`agnos-x86_64`, sha256 `29c4daef…`) under QEMU + KVM, `-m 512M`.
**Severity:** medium.
- **Unprivileged heap exhaustion:** any ring-3 process can use up the kernel heap in about 18 s, and after that no
  process can create an epoll instance.
- **Design pressure:** every library that wants a one-fd readiness wait has to hold a process-wide instance instead
  of a short-lived one.

## What happens

`epoll_create#19` takes a 128 B watch list from the kernel heap (`kernel/core/syscall.cyr:11697`), and the list grows
to 2 KB at the ninth watch, which leaves the old 128 B list behind. `close#6` reaches `vfs_close_inner`
(`kernel/core/vfs.cyr:1505`), which has no `VFS_EPOLL` case. It clears the slot, and the list stays allocated.

The kernel says this on purpose (`kernel/core/syscall.cyr:10397`; ABI row 19, "⚠ The list is never freed"):
`vfs_fd_inherit` copies the fd entry, so a child that inherited the instance names the same list, and freeing it on
one close would leave the other copy dangling. The comment ties a real fix to the per-OFD fd-table redesign, which
the roadmap carries unslotted (the "Per-OFD `flock`" row).

**Measured:** a ring-3 loop of `epoll_create` then `close` ran **1,690,592 pairs in 17.9 s** before `epoll_create`
returned -1, which is about 216 MB at 128 B each.
- It **stays** -1: a further `epoll_create` after the loop also failed.
- `udp_bind#51` still succeeded, because its buffers come from the boot pool.
- Other heap users after exhaustion were not measured.

## Who it affects

- **Any process at all.** The loop needs no privilege. No path in the kernel frees an epoll watch list (no `kfree`
  names one, `ep_grow` included), so a dead process's lists are not returned either. That is read from the code,
  not measured; the loop above ran in one process.
- **Every library that wants one readiness wait on one fd.** The ABI tells callers to keep one instance, because a
  create per wait leaks (row 21: "⛔ Keep ONE instance for it"), and cyrius's peer issue says the same
  (`cyrius/docs/development/issues/2026-11-08-agnos-fd-wait-ready-and-sock-connect-deadline.md`). A library therefore
  has to hold process-wide epoll state that it would otherwise not need.
- **taar** (the network substrate behind whirl, dig and yo) is one such library. Its next AGNOS step tells a reset
  from a clean close: when `sock_recv#49` answers -1, ask `EP_TCP | conn`'s readiness, where `EPOLLERR` means the
  connection died and `EPOLLRDHUP` means a FIN. Without this fix, that means a process-global instance, plus a
  SET and DELETE per check, in a library whose 0.7.1 release had just removed its last process-global socket state.

## The ask

**Free a watch list when the last fd slot naming it closes.** No OFD layer is needed for this. Pipe buffers
already work this way: on a pipe-end close, `pipe_buf_referenced` (`kernel/core/vfs.cyr:1229`) scans every fd slot
for the buffer under `fs_spin_lock`, and `pipe_buf_put` frees it when none names it. The steps for epoll:

1. **On close:** an `ep_list_referenced(list)` scan over `VFS_EPOLL` slots' `payload[2]` covers inherited copies the
   same way, and the close frees the list when nothing else names it.
2. **On growth:** `ep_grow` can drop the old list through the same check instead of leaving it behind.
3. **On process exit:** a dead process's epoll slots need the same check wherever the exit path releases its fd
   table.

The scan only runs when a `VFS_EPOLL` slot closes, which is rare next to reads and writes.

**Related, and narrower:** what taar wants from epoll is one bit — was this connection reset, or did it close
cleanly? A distinct `sock_recv#49` answer for a dead connection (say -2, with -1 kept for a drained FIN) would give
that with no instance at all. It would also let any `#49` caller report `ECONNRESET` the way Linux `read(2)` does.
Either fix serves taar; the leak is worth fixing regardless.

## What taar does meanwhile

taar does not use epoll yet. Its reset detection is a 0.7.x roadmap item. It waits on cyrius's `EP_TCP` / op-3
peer (`cyrius/docs/development/issues/2026-11-04-agnos-epoll-timeout-epollout-tcp-ids-peer.md`) and now on this
issue, which decides whether taar must hold a process-wide instance.
