# 2026-12-28 — A directed yield sometimes waits for the timer

**Status:** 🔴 OPEN. Found by the full sweep of 1.59.0; **not new in it**.
**Checked against:** agnos 1.58.4 and 1.59.0.
**Severity:** low. Nothing is wrong or lost. A program that hands over with `sched_yield_to`#108 can run about 25 times slower for a while.

## What happens

`ipc-wait-smoke`'s `yield-handoff` check has two processes hand over to each other 400 times beside a busy third one, and wants less than 1 ms a
round. Most runs take 0.2 – 0.6 ms. Some take 3 – 10 ms for the whole run, and nothing between was seen.

Measured on 2026-12-28 at `-smp 4` (KVM), four guests at a time on a host that was busy with other work (load average 11 – 14 on 16 threads):

| Kernel | Runs | Failed | Slow runs, ms a round |
|---|--:|--:|---|
| 1.58.4 | 12 | 3 | 2.9, 8.6, 9.4 |
| 1.59.0 | 12 | 1 | 9.9 |

In the sweep the row failed twice beside other rows (6.8 and 9.4 ms) and passed alone.

## What is not known

- **The cause.** 9 – 10 ms is close to one 10 ms timer tick, as if the kick to the target's CPU were lost or came too early in most rounds and the tick
  found the work instead. That is a guess from the number.
- **Whether it needs a busy host.** It was not measured on a quiet one, nor on hardware.

## How to see it

Run `IPCW_SMP=4 sh scripts/smoke/ipc-wait-smoke.sh` a few times beside other work, and read `ns_per_round` on the `yield-handoff` line.
