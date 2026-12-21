# 2026-12-21 — Ring 3 has no threads, so a server answers one client at a time and a program cannot wait and listen

**Status:** ✅ KERNEL HALF DONE in 1.58.0: `thread_create`#117, `thread_exit`#118, `futex`#119, `thread_self`#120. All four asks: a context in the
caller's address space with its own stack and entry and the same descriptors; wait and wake on a user word; a thread pointer per thread; one exit for a
thread and one for the process. Invariants: [`docs/architecture/threads.md`](../../../architecture/threads.md); ABI rows #117–#120 and § 4.12; gate
`scripts/smoke/thread-ring3-smoke.sh`. The three things this file said the tree assumed: a user range under a lock (`munmap`#28 refuses a range that a
sibling's call is using), the later use of a checked range (the same rule), and everything keyed by pid (it is keyed by the process, or by the thread where that is
what was meant). The process table went from 16 slots to 48, shared by processes and threads.
⚠ **The table below is not measured again yet.** hoosh and thoth build against cyrius's thread peer, which still runs a body inline: filed as
`cyrius/docs/development/issues/2026-12-21-agnos-sys-thread-117-120-peers.md`. What was measured is the kernel: two threads run at once, a thread asleep in
a read holds up nobody, and a futex round trip costs about 0.1 to 0.2 ms on KVM at `-smp 4`.
*(Filed from thoth **0.56.4**, on hoosh's behalf as much as its own. No file or roadmap row asks for this today.)*
**Checked against:** agnos **9973c772** (1.57.20), syscalls 0–116, and cyrius **6.7.24**, whose `lib/thread_agnos.cyr` runs a thread's body inline because
the kernel "has no clone/futex".
**Severity:** feature gap, medium. Everything works. It works one thing at a time.

## What happens

cyrius's `thread_create` starts a second thread on Linux, macOS and Windows. On agnos it calls the body and returns when the body does
(`THREADS_CONCURRENT = 0`). A worker pool therefore has no workers, and a thread that waits for its creator would wait for ever.

Measured with hoosh 2.12.5 in ring 3, in front of a scripted model. Request B is sent 0.5 s after the first byte of A, whose reply lasts 12 s:

| | First byte of a request alone | First byte of B |
|---|---|---|
| agnos | 6 ms | **11,508 ms**, once A was finished |
| Linux, the same hoosh | 2 ms | 1 ms |

## Who it affects

- **hoosh** is the system's inference gateway. It says so itself at start: "no second thread on this target: requests are served one at a time, and nothing
  runs on a timer". One slow model holds up every program that asks for one. Its periodic health probe and catalog refresh, and its trace export, do not run at all.
- **thoth** runs a network call on a worker so that its screen and keys stay alive. Here the call runs on the one thread. A silent stream is now handled from an
  idle turn, but nothing reads the keyboard before a reply's first byte, so Esc does nothing until the deadline.
- **Any library that parallelises** (sigil's batch verify) gets the right answer at a single thread's speed.

## The ask

Enough for cyrius to write a real peer, whatever the calls look like:

1. **Create:** a new schedulable context in the caller's address space, with its own user stack and entry point. The fd table should be shared too: a worker is
   handed a connection by number.
2. **Wait and wake on a user word** (a futex), so a lock or a queue sleeps instead of spinning.
3. **A thread pointer per thread,** for thread-locals.
4. **Two kinds of exit:** this thread, and the whole process.

`fork`#96 is not a substitute for a gateway: it copies the address space, so its children would not share a cache, a budget or a health table.

**What in the tree assumes this does not exist.** `docs/architecture/net-concurrency.md` § 9 lets a syscall copy user memory under a net lock because "agnos has no
address-space-sharing unmapper": with threads, one can `munmap` a buffer another has passed to `sock_send`#48. Every check of a user range followed by a later use
needs the same look. So does whatever is keyed by pid today: the fd table, socket ownership, channel claims and the lifecycle.

Two notes that read as if this were done: the roadmap's `ai-hwaccel` row says the precondition "once agnos has threads" has fired, which is true of kernel threads alone,
and cyrius's peer says it waits for per-process kernel stacks, which shipped at 1.57.6.

## How to confirm it

The table above: B's first byte should come in milliseconds while A is still streaming. cyrius's concurrency tests are guarded by
`THREADS_CONCURRENT` and would run here once the peer sets it.
