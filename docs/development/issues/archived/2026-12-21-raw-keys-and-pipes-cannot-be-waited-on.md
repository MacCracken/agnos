# 2026-12-21 — `epoll_wait` cannot watch the console's keys or a pipe, so a program that needs either one has to poll

**Status:** 🟢 FIXED in agnos 1.58.0. `epoll_ctl`#20 op 3 takes either end of a pipe, and `EP_KEYS` (0x20000), the raw key ring `kbscan`#42 drains.
The console FD is still refused (-1): its line is assembled by the reader, so the kernel has no "a line is ready" to report before one comes. A
program that wants lines beside other events watches `EP_KEYS` and answers each event with the non-blocking `read`#5. ABI rows #20, #21, #42;
`docs/architecture/blocking-waits.md` § epoll_wait; gate `scripts/smoke/epoll-smoke.sh` P1-P9 and Q0-Q6 (all red on 1.57.20). Left for cyrius: `fd_wait_ready` still
answers -9 for a pipe and for the console, and its peer has no `EP_KEYS`.
*(Filed from thoth **0.56.4**. It is the rest of [no readiness wait on one fd](2026-11-06-no-readiness-wait-on-one-fd.md), which 1.57.18 closed for sockets,
channels, signalfds and timerfds.)*
**Checked against:** agnos **9973c772** (1.57.20) and cyrius **6.7.24**, whose `fd_wait_ready` answers -9 for both.
**Severity:** low. The polling is cheap. What is missing is a wait for whichever comes first.

## What happens

`epoll_ctl`#20 op 3 takes a socket, a channel endpoint, a signalfd or a timerfd (`ep_ctl_set`, `kernel/core/syscall.cyr:10439`). Measured: -1 for fd 0 when it is the
console, -1 for a pipe's read end, and -1 for its write end.

A cooked read of the console, and a read or write of a pipe, do sleep in the kernel. But a full-screen program takes raw keys through `kbscan`#42, which never waits, and
a program with two things to listen to cannot sit in a blocking read of one of them.

So each of them polls with `kbscan` or a non-blocking `read`, and `pause`#14. Measured over 10 s in ring 3, with nothing happening:

| | Wake-ups | Time in the call | QEMU's CPU on the host |
|---|---|---|---|
| `kbscan` and `pause` | 1,001 | 15 ms in all, 43 µs at worst | 0.16 s |
| one `epoll_wait` with a 10 s timeout | it sleeps | | 0.05 s |

That is 0.15 % of a CPU and up to 10 ms of delay a key. It is not a performance problem. It is 100 wake-ups a second in each such program for as long as it
is open, which a laptop would feel. No iron was measured.

## Who it affects

- **thoth, cyim and chakshu** poll `kbscan` for their keys. thoth's TUI idles in that loop.
- **`thoth acp`** has an editor's pipe on fd 0 and a network stream to watch beside it, and polls the pipe.

## The ask

Two more targets for op 3. The kernel already has the wake-ups: `hid_kb_push` wakes `WK_KBD`, and pipes have `WK_PIPE`.

1. **A pipe end.** `EPOLLIN` when it holds bytes or has no writer left. `EPOLLOUT` when a `PIPE_BUF` write would land whole, or it has no reader left.
2. **The console.** `EPOLLIN` when the key ring is not empty, which is what `kbscan` would drain.

The console needs one decision. For a program that reads whole lines, "a key is in the ring" is not "a line is ready", and a blocking read after that event
would wait for Enter. Linux reports a cooked terminal only when the line is complete. If one fd cannot mean both, a separate target for the raw ring, as
`EP_TCP` is for connections, would keep them apart.

## How to confirm it

`epoll-smoke.sh` has the phases to copy: a wait that ends on a key injected 50 ms in, on a pipe's first byte, on its last writer's exit, and a 300 ms timeout with nothing.
Two waiters on the console should both wake, and a cooked reader beside a watcher should still get its line.
