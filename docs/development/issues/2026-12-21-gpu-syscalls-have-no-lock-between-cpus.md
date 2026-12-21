# 2026-12-21 — GPU system calls have no lock between CPUs, so two programs can interleave one command ring

**Status:** 🔴 OPEN. Found by reading, in the 1.58.0 hardening sweep. Not observed, and it cannot be on QEMU, which has no GPU this kernel drives.
**Checked against:** agnos 1.58.0. `gpu_dispatch`#82 to `gpu_recover_op`#94, `kernel/core/gpu.cyr` and the arms in `kernel/core/syscall.cyr`.
**Severity:** medium on real hardware with two or more CPUs. Wrong pixels, or a dispatch that times out. The damage stays in the GPU's own memory window.

## What happens

A system call runs with interrupts off, so nothing else on **its** CPU can come between two writes to the command ring. Another CPU can. The compositor
and a client each making a GPU call at the same moment both read the ring's write pointer, write their packets there and ring the doorbell.
`gpu_batch_active`, the batch state, is one global with the same problem. A texture or edge list in a shared buffer is checked by `gpo_validate_*` and
read again when it is dispatched, so another process can change it in between.

Threads (1.58.0) add nothing: one process's calls already take turns under its process lock.

## Why it was not fixed with the rest

The fix is one lock around #82–#94, and the GPU work done when a process dies has to take it too, from the timer interrupt in one case. A mistake there
hangs the desktop, and no machine available to the sweep could show either the bug or a hang. It needs an iron run.

## The ask

1. One lock held from the first ring write to the completion check, taken by every arm that touches the ring or the batch state, and by the release a death runs.
2. A dispatch that times out must drop it.
3. The spin has to answer TLB shootdowns while it waits (`tlb_service_self`), as `tlb_shoot_spin_lock` does.

## How to confirm it

Two processes on two CPUs, each filling its own rectangle in its own colour in a loop, on the desktop machine: today some frames should carry the wrong
colour or `gpu_caps`#89 should count a timed-out dispatch.
