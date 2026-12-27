# The GPU lock: one GPU call at a time (1.58.2)

**Invariant.** Everything that writes the GPU's shared state holds `gpu_lock`, from its first write to its completion check.
That state is the command ring and its write cursor (`gpu_ring_wptr`), the fixed arena slots every submission reuses (done
markers, shader blobs, the rptr report), the GRBM select register, `gpu_batch_active`, the back-buffer flip (`gpu_bb_back`, the
HUBP surface address) and `gpu_scanout_pid`. The contents of a GPU-visible shared buffer (a `#86` carveout window) belong to the
same set: they are written and read only under the lock.

Code: `kernel/arch/x86_64/smp.cyr` (`gpu_spin_lock`, `gpu_spin_trylock`, `gpu_spin_unlock`, `gpu_lock_primitives_ok`),
`kernel/core/gpu.cyr` § THE GPU LOCK (`gpu_enter`, `gpu_leave`, the owed work, the two release paths). Gate:
`scripts/smoke/gpu-lock-smoke.sh` (`tests/gpulock`). Issue:
[`2026-12-21-gpu-syscalls-have-no-lock-between-cpus`](../development/issues/archived/2026-12-21-gpu-syscalls-have-no-lock-between-cpus.md).

## Why one lock, held through completion

A system call runs with interrupts off, so nothing on its own CPU can come between two ring writes. Another CPU could. The
compositor and a client each read the write cursor, wrote their packets over each other's and rang the doorbell. A call that
reuses the shared done marker could see another call's marker. A `#92` batch's `gpu_batch_active` was one global.

Prior art:

- radeon (Linux before the DRM scheduler) held `ring_lock` from reserving ring space to the commit.
- DRI1 had one hardware lock for the whole device.
- amdgpu puts the GRBM / SRBM select register under `srbm_mutex`.

agnos holds the lock through the completion wait as well. The next call reuses the same fixed slots, so finer locking would
need a slot per submission.

## Who takes it

Holders go through `gpu_enter` / `gpu_leave`:

- every GPU system call arm in `ksyscall`: `blit#39`, `#82`–`#94`
- `shm_write#72` and `shm_read#73` on a GPU buffer (`shm_hold_for_copy`)
- `gpu_release_pid`, the death of a process that owned the scanout
- the shutdown quiesce, and the HDMI audio teardown of a `BURN_AUDIO_TEARDOWN` build

Boot-time GPU bring-up runs before any process exists, and takes no lock.

## Shared buffers while a GPU call runs

A `#92` op checks a buffer and then it is read again: by the GPU for a texture or an edge list, by the kernel for a vertex list,
which may be an ordinary `#71` buffer. A list bounds where the GPU writes, and nothing downstream clips. So, while a GPU call
runs:

- **No copy changes a buffer.** With a GPU present, every `shm_write#72` and `shm_read#73` holds `gpu_lock`, whatever the
  buffer (`shm_hold_for_copy`). `shm_write` allows a write by a process that does not own the buffer, by design, and that write
  was the hole. Without a GPU, no GPU call reads any buffer (each refuses on `gpu_present == 0` first) and no `#86` buffer exists,
  so copies take no lock. `gpu_present` is set once at boot and cleared only by the shutdown quiesce.
- **No buffer goes away or comes back under another name.** A system-call arm enters through `gpu_call_enter`, which freezes
  the buffer table (`shm_gpu_frozen`). A free during the call kills the id at once, but keeps its address, size and page until
  `gpu_call_leave`. That is how a free already treated a copy in flight (`shm_users`). The slot cannot be taken again until
  then.
- **The free never waits.** A death in the timer interrupt frees its buffers too (`shm_release_pid`), and it may take only
  `slot_lock`. `shm_thaw_released` counts the frees given back at a call's end.

A `#92` batch that fails partway now submits what it had queued, and waits for it, before it returns. Before, those packets were
left in the ring past the CP's write pointer, and the next caller's kick ran them: against arena slots that caller had rewritten,
and buffers that might be gone.

The shutdown quiesce sets `gpu_present = 0` under the lock, so no GPU call rings the halted engines afterwards.

## Rank

`gpu_lock` is the **outermost** spinlock. It is taken holding no other spinlock; a system call may hold its process lock
(`tg_klock`), which sleeps and sits outside the spin order. Under it a GPU path takes:

- `console_lock` (every `kprint`)
- `slot_lock` (`shm_hold`)
- heap / pmm (a write-combining remap)
- `fs_lock` (`klug_spill`, from a dispatch or CP-DMA timeout's forensic dump, the arena audit and the HDMI modeset)

So `gpu_lock < fs_lock`, and nothing may wait for `gpu_lock` while holding `fs_lock`.

A holder never waits on a queue, yields or sleeps. Every GPU wait is a bounded busy wait (`gpu_udelay`, the vblank and DCN
holds, 100 ms completion watchdogs), and a dispatch that times out returns through `gpu_leave` like any other.

The spin answers TLB shootdowns (`tlb_service_self`), as `tlb_shoot_spin_lock`, `fs_spin_lock` and the four disk locks do. A
CPU spinning at IF=0 takes no IPI, so without the service every shootdown another CPU sends meanwhile (`munmap`, an address
space's teardown) would wait for the holder's whole call. A GPU window's write-combining remap (`vmm_remap_wc_2mb`) sends none:
it flushes only the calling CPU. Under `gpu_lock` only the self-test sends one.

**How long a sender waits.** A CPU inside a GPU call answers when the call returns: up to 100 ms of waiting for the device, and
about half a second more when a timeout spills the log. A sender therefore waits one second of real time (`TLB_SHOOT_WAIT_MS`) and
at least 2,000,000 turns of its loop, so that a sender a hypervisor had stopped looks again before it gives up. Through 1.58.3 it
waited the turns alone, 47 ms on archaemenid. The exceptions are the operations of `gpu_modeset_op#93` that measure the refresh
rate: `PIXCLK` and `RECOMMIT` hold their CPU for about 2 s, `VTOTAL` for about 5 s, and `TRANSMIT` for about 2 s in an `HDMI_ATOM`
build. A shootdown sent during one gives up (`tlb_shoot_timeouts` counts those).

A sender that gave up leaves a stale-TLB risk. The CPU that owes the answer keeps the request and flushes when it takes the next
interrupt. Until it has taken a request, later senders ask it and give it 1 ms (`TLB_SHOOT_OWED_MS`): `munmap` sends one
request for each 2 MB page.

A sender holds no spinlock that another CPU can be waiting for (only the self-test sends one under `gpu_lock`, whose waiters
answer), so it cannot deadlock with a spinner. It does wait for a CPU that spins on any other lock. Those are short holds.

⚠ **What it costs.** A CPU waiting for the lock spins at IF=0 and takes no tick, as a CPU waiting for `fs_lock` does. Under
the self-test's 200 µs holds, three spinners held three of four CPUs. Real GPU calls are much shorter, except on a hang, when
the desktop is broken anyway. A sleeping lock would free those CPUs. It is not built: the interrupt and console callers need
the try form either way, and the per-CPU op buffers of `#92` / `#93` (R4, `blocking-waits.md`) forbid a wait once a call has
started.

## Work that cannot wait is owed

Two callers may only **try** the lock:

- A death from the timer interrupt (`gpu_release_pid_isr`, a kill that meets the process in ring 3). An interrupt may not
  spin through another CPU's 100 ms completion wait.
- The console's pan commit (`gpu_pan_commit`, called from `fb_scroll_up` under `console_lock`). A GPU holder prints, so a
  spin here would close a `console_lock` / `gpu_lock` cycle.

Each **publishes** its work first (`gpu_owed_pid`, `gpu_pan_owed`), then tries. When it wins, it runs the work itself through
`gpu_leave`. Owed work runs at three points:

- `gpu_enter`, right after it takes the lock;
- `gpu_leave`, before it releases;
- `gpu_leave`, after the release, through a try loop.

The last one is what makes the protocol whole. A try that failed did so while somebody held the lock, and that holder's
release comes after the failed try, so its look after the release sees the work. On x86 the publish is ordered before the
try's `xchg`, and the release's `xchg` before the look, so the two sides cannot both miss.

Running owed work at `gpu_enter` keeps a recycled pid safe. A new process given a dead owner's pid cannot present before the
predecessor's hand-back has run.

The owed work never prints and never takes `fs_lock`: it can run under `console_lock` or in the timer interrupt. The hand-back
sets `klug_spill_owed`, and the log spill runs at the next system call exit, as before.

`gpu_release_pid` (exit, a fault, a kill the killer runs) waits for the lock. Its first look at `gpu_scanout_pid` needs no lock:
the last thread out runs the death chain (`threads.md`), so nothing can make the dying process the owner now. It looks again
under the lock, and spills the log after `gpu_leave`.

## What the gate proves, and what it cannot

QEMU drives no GPU, so every GPU call there returns early, but inside the lock. A `GPU_LOCK_SELFTEST` build checks the lock
itself:

- no two holders at once (`overlap`)
- a 200 µs hold, so the other CPUs contend
- a TLB shootdown sent from inside every 16th hold (`tlb_timeouts` must stay 0), also while another CPU stays silent for 300 ms,
  and while one waits 1.5 s for `fs_lock` or for the NVMe disk's lock
- one CPU silent for 5 s, at the end: one sender gives up after a second, the later ones give it 1 ms each, the request stays in
  its slot, `munmap` of 16 MB takes less than 2.5 s, and the CPU is waited for in full once it is back
- a scanout owner faked where there is no display (`gpu_blit_present` names the caller, `gpu_display_restore_console` hands
  it back)
- the buffers freed during a GPU call (`shm_deferred`): two processes create, write, check and free buffers beside the hammers,
  and afterwards all 16 slots must be creatable again

`gpu_recover_op#94` with the arm `'LKRE'` prints the counters; `'LKSL'` keeps the calling CPU silent for `arg2` ms (or
holds one of those locks that long, by `arg3`), and with 0 prints what the senders saw. `gpu-lock-smoke.sh` boots it at `-smp 1` and `-smp 4`. At
`-smp 4`, twelve owners are killed while they run in ring 3, each meets a busy lock, and every hand-back runs owed (`restores=18`,
`owner=-1`). These mutants fail it:

| Mutant | What the smoke saw |
|---|---|
| no lock | 10,711 overlaps |
| no TLB service in the spin | `RACE` took 332 s instead of about 1 s, past the smoke's limit |
| the sender's limit in turns alone | 3 gave up, one for each 300 ms silence |
| no TLB service in `fs_spin_lock` | 1 gave up on the CPU waiting for `fs_lock` |
| no TLB service in `nvme_spin_lock` | 1 gave up on the CPU waiting for the disk's lock |
| a full wait for a CPU that already owes an answer | 5 gave up in 5 s, and `munmap` of 16 MB took 3.7 s |
| 1 ms for every CPU once one owes an answer | the boot self-test's `tlb: HANDSHAKE PRIMITIVES BROKEN` |
| no wait at all for a CPU that owes an answer | the shortest of those waits was 0 |
| the request cleared when its sender gives up | it vanished from the silent CPU's slot |
| a CPU that owed an answer never waited for again | its 300 ms silences were not waited for |
| a wrong clock scale for the limit | gave up after 376 ms |
| no owed work | the run never finished, and the dead owner kept the screen |

⚠ **Not shown here:**

- a real ring, a real hang, or a GPU-visible buffer (`#86` answers -1 on QEMU, and copies take the lock only with a GPU
  present)
- that the freeze keeps a `#92` call's view of a buffer intact: on QEMU no GPU call reads a buffer. The smoke shows that frees
  during a call are deferred and given back, and that none is lost.
- the pan's owed path (the pan is armed only with a display)
- the after-release look in `gpu_leave` on its own. It is reasoned, not measured: while the hammers run, the next `gpu_enter`
  runs the work anyway, so this smoke cannot tell a kernel without the look from one with it. The look matters when the GPU
  goes quiet right after a failed try.

For the desktop machine, `tests/gpulock` has `gplk iron [seconds]`, the issue's own check. Two programs each fill their own
rectangle in their own colour (`#88`) and read it back (`#90` into a `#86` buffer, then `#73`). Every pixel must come back in
its own colour, and no call may fail.
