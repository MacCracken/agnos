# AGNOS Kernel Architecture

> **Last Updated**: 2026-07-13 (v1.54.x GPU / sovereign-compute arc)
>
> Multi-arch (x86_64 primary; aarch64 non-primary), **syscalls 0–81** (dispatch reaches #81), 40+ subsystems. Built with cyrius 6.0.56 (pinned in `cyrius.cyml`). The x86_64 multiboot2 kernel has grown past **1.4 MB** (live size in [`../development/state.md`](../development/state.md)). Identity-maps 0–4 GB so QEMU's ACPI tables (~`0x07FE0000`) are reachable. Memory isolation under SMAP verified at boot via `stac`/`clac`-bracketed test (`Memory isolation: PASS` checkpoint, v1.27.1+). **Iron-validated on archaemenid (NUC AMD Zen)**: boot-to-shell MVP cleared at Attempt 68 (1.30.9) with a typeable USB-HID keyboard; the storage stack (NVMe/AHCI/USB-MS), the r8169 NIC + DHCP networking stack, ext2/4 write, and exec-from-disk (a static ELF64 program run in ring 3 from the FS, 1.40.x) all iron-validated since. **The interactive shell is the userland `agnsh` (agnoshi), exec'd in ring 3 off the ext2 root by kybernet (PID 1, 1.41.4)** — the first userland binary promoted to a system component; the in-kernel `shell()` shrank to a recovery REPL (1.41.9). The 1.43.x graphics/input arc is **iron-complete** (burn 1439 plays cyrius-doom in-game on real Zen, keyboard-driven). The kernel has since advanced to **1.54.19**: the **1.52.x HDA audio** arc (ring-3 `snd_*` #64–69 + two-process mixing), the **1.53.x raw-block / native-install** arc (`blk_*` #75–81, userland GPT/mkfs), and the **1.54.x GPU / sovereign-compute** arc (AMD gfx90c, iron-only) have all **iron-validated on archaemenid** since. The 1.42.x perf/hardening + sysinfo/klug and 1.44.x preemptive-ring-3 / multi-threading arcs were QEMU-validated at the time of writing. See [`../development/state.md`](../development/state.md) for the live subsystem rollup + open items.
>
> For live binary sizes per arch, per-cut size trajectory, source line counts, sibling pins, and test surface, see [`../development/state.md`](../development/state.md).

## Boot Sequence

### x86_64

```
UEFI firmware
  -> gnoboot (sovereign UEFI bootloader, PE32+ EFI Application)
    -> Path-C sovereign boot-info struct (magic 0x41474E4F, 80 bytes)
    -> ELF64 multiboot2 kernel mapping + jmp rax handoff
      -> RDI = &boot_info convention (v1.30.0+ ABI break)
      -> Cyrius kernel agnos.cyr orchestrator (sh scripts/build.sh)
        -> Serial I/O (COM1), GDT+TSS, IDT, PIC, Local APIC
        -> Page tables, PMM, VMM, kernel heap
        -> Process table, scheduler, SYSCALL/SYSRET
        -> ELF loader, VFS, initrd, device drivers
        -> PCI scan; storage (NVMe / AHCI / USB-MS / VirtIO-Blk / RAM-disk + 5-backend block layer + GPT)
        -> networking (VirtIO-Net / r8169 GbE + ARP/IPv4/UDP/TCP + DHCP)
        -> GPU: PCI probe -> PSP fw-load -> engine start -> GPUVM/FB-aperture -> compute queue (iron-only, no-op if no AMD GPU)
        -> filesystems read+write (mount-routed VFS: ext2/ext4 at "/", FAT12/16/32 + exFAT at /mnt/*)
        -> Native xHCI + USB-HID-boot keyboard (Phase 1-5)
        -> SMP init (APIC, IPI, trampoline, per-CPU stacks)
        -> syscalls 0-81 (FS verbs, signals, epoll, timerfd, pipes, mmap/munmap, exec-by-path,
             uname/sysinfo/klug, execwait, fbinfo/blit/uptime_ms/sleep_ms/kbscan, snd_* audio #64-69,
             shm #71-74, raw-block blk_* #75-81 with blk_write#78 gated)
        -> preemptive ring-3 scheduler (kthread_create + preempt gate, timer-driven time-slicing)
        -> kybernet (PID 1) -> exec /bin/agnsh (userland shell, ring 3) | in-kernel recovery shell on fallback
```

PID 1 (`kybernet`) loads `/bin/agnsh` — the agnos-target build of the agnoshi shell — off the ext2 root via `elf_load_from_file` and runs it in **ring 3** (`exec_and_wait`), reaping it on exit (1.41.4). The full interactive shell now lives in userland; the in-kernel `shell()` is the boot **recovery fallback** only, entered solely when `/bin/agnsh` can't be loaded (1.41.9).

The pre-v1.30.0 multiboot1 + 32→64 shim path (GRUB/`qemu -kernel`) is retired. See [`../development/path-c-sovereign-uefi.md`](https://github.com/MacCracken/agnosticos/blob/main/docs/development/path-c-sovereign-uefi.md) (in agnosticos) for the boot-info ABI design.

### aarch64

```
qemu-system-aarch64 -M virt
  -> DTB -> EL2-to-EL1 transition
    -> PL011 UART serial init
    -> GIC interrupt controller init
    -> ARM generic timer init
    -> Cyrius kernel main() (sh scripts/build.sh --aarch64)
      -> PMM, kernel heap
      -> Boots to serial output on QEMU -M virt
```

## Memory Map

```
0x000000 - 0x001000  Real-mode IVT (unused)
0x001000 - 0x002000  PML4 (boot identity map)
0x002000 - 0x003000  PDPT (1 GB huge pages for 0-4 GB at PDPT[0..3])
0x003000 - 0x004000  PD   (2 MB huge pages for 0-1 GB; per-process variants live elsewhere)
0x100000 - 0x1??000  Kernel code + data (live size in ../development/state.md)
0x200000 - 0x1000000 Available physical memory (2 MB - 16 MB)
0xFEE00000           Local APIC MMIO
0xFED90000+          IOMMU (VT-d) register window when ACPI DMAR is present
BAR5 (PCI-assigned)  AMD GPU MMIO register aperture — 512 KB (0x80000), UC-mapped (VA==PA). Iron-only; absent w/o an AMD GPU.
0xF70000000+         GPU UMA compute carveout (CPU-physical) via the BIOS FB aperture — 3 GB (MC base 0xF400000000);
                     the compute arena sits at +0x80000000 = CPU-phys 0xFF0000000 / MC 0xF480000000 (2 MB UC),
                     reached with ZERO page tables (no GART). Values from gpu_regs.cyr / gpu_vm_setup() in kernel/core/.
```

**DMA pages: the device gets PHYS, the CPU gets the direct map (1.57.7 NICs, 1.57.8 xHCI/HID/MSC).** `pmm_alloc`
draws from `[0x400000, 0x10000000)` — the window a ring-3 PT_LOAD may map over under its own CR3 — and driver code runs
under whatever CR3 is live (hid_poll from the 0x51 MSI-X ISR and the BSP tick, block I/O from syscalls). So a DMA
page's physical address goes only into descriptors, TRBs, contexts and device registers; every CPU load/store into it
goes through `dma_kva(phys)` (= `DIRECTMAP_BASE + phys`, mirrored into every CR3, never user-reachable). In the
xHCI stack that is the `xhci_{dcbaa,cmd_ring,evt_ring,desc_buf}_kva` twins, `xhci_zero_page(phys)` (which converts),
direct-map slot-table bases (whose stored values stay phys), and a `dma_kva` at each per-slot / per-endpoint
site; a TRB address that is COMPARED with a Transfer / Command Completion event's TRB pointer stays phys. Proven by
`scripts/smoke/xhci-shadow-smoke.sh`, which runs the command / EP0 / MSC bulk / HID paths under a CR3 whose whole
pool window maps junk. ⚠ The alias is only valid after `cr3_load(0x1000)` (see CLAUDE.md) — which is why
`hid_reclaim_selftest`, whose rings now go through it, runs after that switch.

Live binary size + per-cut trajectory lives in [`../development/state.md`](../development/state.md). Identity-map ceiling extended to 4 GB at v1.25.0 so QEMU's ACPI tables resolve; the per-process PD-copy loop at `proc_create_address_space` mirrors that ceiling into every address space (v1.25.1). The XHCI BAR for AMD FCH 1022:1639 sits below 4 GB and is remapped strict-UC (PWT=1+PCD=1+PAT=0) on top of the identity map per Repair (X) at v1.30.x (kernel/core/vmm.cyr `vmm_remap_uc_2mb`).

**Device-BAR memory types are page-table edits, and KVM enforces them (1.57.8).** `vmm_remap_uc_2mb(phys)` rewrites the 2 MB PDE that covers `phys` to UC, so whatever else lives in that 2 MB goes UC with it. Two rules follow. (1) `pci_bar_64` / `pci_bar0_64` answer **MMIO addresses only** — an I/O BAR answers 0, like an unimplemented one (`core/pci.cyr`); until 1.57.8 an I/O BAR answered its port base, the virtio cap walks (whose `VIRTIO_PCI_CAP_PCI_CFG` cap names BAR0, virtio-net's legacy I/O BAR) handed `0x6060` to `vmm_remap_uc_2mb`, and PD[0] — the boot page tables and the kernel's first megabyte of code — went UC. (2) `vmm_remap_uc_2mb` refuses any `phys < 4 MB` (the kernel image, boot tables and BSP boot stacks; no BAR lives there) and prints `vmm: UC remap of the kernel low 4 MB refused`, which is in `SMOKE_INVARIANT_DENY`. ⚠ **TCG ignores memory types**: a wrong UC/WC mapping is invisible under `-cpu max` and costs ~10x under KVM (every console line took ~1.45 s). Likewise a direct-map access before `cr3_load(0x1000)` is merely lost under TCG but traps once per store as unassigned MMIO under KVM. `scripts/smoke/kvm-net-boot-smoke.sh` boots a PLAIN kernel + virtio-net under KVM and bounds both (`kybernet: exec` by 20 s kernel time; `PMM: 2mb_top_region` -> `kernel CR3: own PML4` by 500 ms).

## Subsystem Diagram

```
┌─────────────────────────────────────────────────────────┐
│   agnsh — userland interactive shell (ring 3, /bin/agnsh)│
│   exec'd from the ext2 root by kybernet; full verb set   │
│   + AI/intent features; reaches the FS via syscalls       │
├─────────────────────────────────────────────────────────┤
│   In-kernel recovery shell() — boot fallback only (813    │
│   LOC after 1.41.9 shrink). Kept verbs: help cd pwd ls    │
│   cat run mv rm sync reboot + uptime/lspci/cpus/net/      │
│   parts/date diagnostics. Repairs a broken /bin/agnsh.    │
├─────────────────────────────────────────────────────────┤
│              kybernet (PID 1 Init)                       │
│   loads /bin/agnsh, exec_and_wait in ring 3, proc_reap   │
├─────────────────────────────────────────────────────────┤
│        Syscall Interface (0-81; dispatch reaches #81)   │
│  exit(0) write(1) getpid(2) spawn(3) waitpid(4)        │
│  read(5) close(6) open(7) dup(8) mkdir(9) rmdir(10)    │
│  mount(11) sync(12) reboot(13) pause(14) getuid(15)    │
│  kill(16) sigprocmask(17) signalfd(18)                  │
│  epoll_create(19) epoll_ctl(20) epoll_wait(21)          │
│  timerfd_create(22) timerfd_settime(23) umount(24)      │
│  pipe(25) mmap(27) munmap(28) getdents(29) unlink(30)   │
│  rename(31) link(32) stat(33)   [a4=r10 4th arg, 1.41.3]│
│  uname(34) sysinfo(35) klug(36)   [1.42.x sysinfo/klug] │
│  execwait(37)                     [1.43.0 nested exec]  │
│  fbinfo(38) blit(39) uptime_ms(40) sleep_ms(41)         │
│  kbscan(42)                       [1.43.x gfx/timing/in]│
│  [26 write_boot_checkpoint = diagnostic]                │
│  [waitpid(4) NON-BLOCKING poll since 1.44.9: -2=WOULDBLK]│
│  43-63 spawn_path/getrandom/net/present/winsize/symlink │
│  snd_* audio 64-69 (1.52.x) · readlink 70 · shm 71-74   │
│  raw-block blk_* 75-80 + readdir 81 (1.53.10; write#78 gated) │
│  [no GPU syscall row yet — ring-3 gpu_* band is C2h]     │
├──────────────────┬──────────────────────────────────────┤
│  ELF Loader      │  VFS — mount-routed (prefix → backend)│
│  static ELF64    │   ext2-file/dir, FAT/exFAT write-fd,  │
│  exec-from-disk  │   device/memfile/signalfd/epoll/      │
│  ring 3, reaping │   timerfd/pipe                        │
│  per-process AS  │  Initrd, Device drivers (serial)     │
├──────────────────┼──────────────────────────────────────┤
│  Scheduler       │  PCI Bus (config scan)               │
│  preemptive RR   │  Net: VirtIO-Net + r8169 GbE         │
│  timer-sliced    │  IP/UDP/TCP + ARP + DHCP client      │
│  kthread_create  │                                      │
│  preempt gate    │                                      │
│  CS/SS per-proc  │                                      │
│                  │  Block layer (5 backends): NVMe /    │
│                  │   AHCI / USB-MS / VirtIO-Blk / RAM   │
│                  │  GPT partitions                      │
│                  │  FS read+write: ext2/4 (/), FAT +    │
│                  │   exFAT (/mnt/*) — content-write via  │
│                  │   the VFS_SEC_WFILE syscall fd        │
├──────────────────┼──────────────────────────────────────┤
│  Process Table   │  VMM (2MB pages, user-accessible)    │
│  16 slots, 168B  │  Kernel Heap (slab, 8 classes)       │
│  CR3 per-process │  PMM (bitmap, 4096 pages)            │
│  Signals, Epoll  │  Kernel Stdlib (kstring, kfmt)       │
├──────────────────┴──────────────────────────────────────┤
│  SMP (APIC, IPI, trampoline)  │  Page Tables (per-proc) │
│  Timer (APIC ~100Hz)          │  Keyboard (PS/2 + USB-HID-boot via xHCI) │
│  PIC (8259A)  Local APIC      │  IDT (256 vectors)      │
│  GDT (5 seg + TSS)            │  Serial (COM1 0x3F8)    │
├─────────────────────────────────────────────────────────┤
│  GPU / DRM (AMD gfx90c, iron only) — PCI probe + BAR5,   │
│  PSP fw-load → MEC compute engine, FB-aperture GPUVM     │
│  (zero page tables), PM4 ring → hand-assembled gfx90c    │
│  shader dispatch (1.54.x). No-op without an AMD GPU.     │
├─────────────────────────────────────────────────────────┤
│           Path-C sovereign boot-info ABI (v1.30.0+)      │
│      gnoboot (UEFI) → RDI = &boot_info → ELF64 entry     │
└─────────────────────────────────────────────────────────┘
```

## ISR Model

Interrupt service routines are built as bytecode in data buffers at runtime. This works because the ELF `PT_LOAD` segment has RWX permissions.

Timer ISR saves 9 caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11), increments tick counter, sends EOI, restores registers, iretq.

Keyboard ISR reads port 0x60 (scancode), stores in ring buffer, advances head pointer with wrapping, sends EOI. Supports full US QWERTY layout with shift, caps lock, and ctrl modifiers.

## Process Model

Each process has a context block containing all general-purpose registers, RIP, RSP, RFLAGS, CR3, and (since 1.44.3) its own CS/SS selectors. Context switch saves the full register set, restores the per-process CS/SS into the `iretq` frame, and swaps CR3 for per-process address spaces.

Ring 3 transition via SYSCALL/SYSRET with MSR configuration. TSS provides RSP0 for kernel stack on ring transitions.

### Preemptive ring-3 time-slicing (1.44.x)

The scheduler is **preemptive**, not cooperative: a 100 Hz APIC timer drives `do_context_switch`, so a running proc is preempted on a tick rather than only at voluntary yield points (the pre-1.44 model was a cooperative single-core round-robin). Kernel-side threads are spawned via **`kthread_create`** (`kernel/core/proc.cyr`), and a **`preempt_count` gate** (`preempt_disable`/`preempt_enable`) makes the timer's context switch a no-op while a critical section holds the count above zero — so syscall handlers and other non-reentrant regions run un-preempted, while ring-3 work is freely sliced. Each ring-3 proc runs in its **own CR3** (distinct address space, same user VA) and is preempted by the timer **while making syscalls**: the old "per-proc-kstack wall" dissolved because syscall handlers run with `IF=0` (interrupts masked per the SFMASK MSR), so the shared syscall kernel stack can't be clobbered by a concurrently-scheduled proc. The arc landed in stages (1.44.0–10): kthread time-slicing on the shared kernel AS, then preemptive ring-3 for one then two procs each with its own CR3, then **concurrent execution + clean exit** (a finite ring-3 program runs to completion while another ring-3 proc stays live) and **real ELF spawn** (a scheduled ring-3 proc loaded from an actual in-memory ELF64). At **1.44.10** a ring-3 **PARENT** `spawn`(#3)s a child ELF and poll-`waitpid`(#4)s it to exit **entirely from ring 3** — `spawn`#3 copies the user ELF to a kernel staging buffer and runs `elf_load` under the boot/kernel CR3 `0x1000` so the child's page-table pages are reachable (the parent CR3's 256 MB–1 GB mirror gap previously left them unmapped → #UD at the child entry). Consistent with the non-blocking `waitpid` (1.44.9), the parent polls the child's exit code from ring 3 (`-2` = WOULD_BLOCK while the child is still alive) rather than blocking in the kernel — the blocking form needs per-proc kernel stacks first and is deferred. Validated in QEMU by `scripts/smoke/ring3-smoke.sh` (4/4, incl. `ring3: parent spawn+wait OK`) + `scripts/smoke/thread-smoke.sh` (`THREAD_SELFTEST` / `RING3_SELFTEST` build gates); iron burn pending.

Per-process address spaces are created by `proc_create_address_space` (`kernel/core/proc.cyr`, x86-only — guarded by `#ifdef ARCH_X86_64` since v1.27.0). The kernel PD copy (`i<511`) mirrors 0–1 GB of kernel mappings; PDPT[1..3] mirror 1–4 GB. Entry 511 of the kernel PD holds the user-side CR3 stash for KPTI-light. Pages mapped via `proc_map_page` carry `US=1` (`0x87`) for CPL=3 reachability; kernel-mode access from CPL=0 to those pages requires `stac` / `clac` brackets because the boot shim enables SMAP in CR4 (see the v1.27.1 memory-isolation closeout).

### Exec-from-disk (1.40.x) and the userland shell (1.41.x)

A static ELF64 program stored on the filesystem is loaded and run in **ring 3**: `elf_load_from_file` (1.40.9) validates every `PT_LOAD` segment in a pre-pass, builds the per-process address space, then `exec_and_wait` drops to CPL=3 via SYSCALL/SYSRET, the program runs, and `exit()` returns through `iretq` back to the kernel; `proc_reap` / `proc_free_address_space` then tear down the address space and reclaim the proc-table slot (1.40.14). This path is **iron-validated on archaemenid**. A subtlety the iron burn exposed: `boot_info` is copied into a low (<4 GB) kernel buffer at capture (1.40.9), because gnoboot's UEFI image base can be ≥4 GB on a RAM-rich Zen box, and the per-process CR3 only maps 0–4 GB — every later `fb_*` read must be CR3-independent.

This exec path is what carries the **shell separation** (the 1.41.x arc). PID 1 (`kybernet`) loads `/bin/agnsh` off the ext2 root and runs it in ring 3 (`kybernet_exec_agnsh`, 1.41.4); the full interactive shell — verb set, line editing, AI/intent features — is now the userland `agnsh` (agnoshi) binary, reaching the filesystem entirely through syscalls. The in-kernel `shell()` shrank from 1149 → **813 LOC** (1.41.9) and is now strictly a boot **recovery REPL** — it owns just enough (`help`/`cd`/`pwd`/`ls`/`cat`/`run`/`mv`/`rm`/`sync`/`klug`/`reboot`/`poweroff`/`halt` + non-write diagnostics — the `reboot` this sentence has claimed since 1.41.9 only became REAL in 1.56.60, which also added `poweroff` and made `halt` a power operation instead of a loop-exit sentinel) to inspect and repair a broken `/bin/agnsh`, and is entered only when no userland shell can be loaded. This locks the permanent kernel↔userland shell boundary: kernel = recovery only, agnsh = full interactive. The ring-3→ring-0 syscall ingress is correspondingly hardened (1.41.5/1.41.6/1.41.10): fd type-confusion checks on epoll/timerfd fds, a 1 GB user-VA ceiling on `is_user_range`, ELF/mmap/spawn bounds, and write-fd pool-leak / write-cap / directory-overwrite guards.

### System-info, graphics, timing, and input syscalls (1.42.x–1.43.x)

Two syscall groups landed after the shell-separation arc, both reachable from ring 3:

- **sysinfo / klug group (1.42.x)**: `uname(34)` writes the 64-byte identity struct, `sysinfo(35)` writes a 40-byte counters struct, and `klug(36)` copies the unified klug log ring (`kernel/core/klug.cyr`) out to a userland buffer. This shipped alongside the 1.42.x kernel perf + hardening work (heap-zero perf, page-map / RBP / reap hardening). **QEMU-validated, iron-pending** (`KLUG_SELFTEST` build gate).
- **graphics / timing / input group (1.43.x)**: `execwait(37)` is a nested `exec_and_wait` of a static ELF64 from the active FS, invoked from a ring-3 syscall frame (1.43.0); `fbinfo(38)` queries the 24-byte framebuffer geometry; `blit(39)` is a kernel-mediated ring-3→FB 32bpp pixel copy; `uptime_ms(40)` returns monotonic milliseconds; `sleep_ms(41)` is a halt-based pacing primitive against the 100 Hz tick; and `kbscan(42)` is a non-blocking raw-scancode drain for ring-3 input. This group is the graphics/timing/input substrate for the first real userland app — **cyrius-doom exec'd from disk in ring 3** — which is **iron-complete** (burn 1439 plays DOOM in-game on real Zen, keyboard-driven; `DOOM_SELFTEST` render smoke + `FB_ANSI_SELFTEST` build gates).
- **Spawning children** (1.57.6): `spawn_path`#43 returns distinct codes, takes a NUL-separated argv form and a clean-fd-table form; the `#62` redirect set and the `CH_ENDOW` endowment are per-process arms cleared by every `#43`/`#37` return; a pipe buffer lives until its last reference anywhere; and a CPU leaves a dead process's CR3 before the reaper may free it: [`spawn-and-fd-lifetime.md`](spawn-and-fd-lifetime.md).
- **Kernel stacks and preemption** (1.57.6, Path 2): every process runs its syscalls AND takes its CPL3 interrupts on its own region-7 kernel stack (the SYSRET state lives in that frame), a switch releases the old process's `on_cpu` fence only after the CPU is off its stack and CR3, only READY processes are ever switched to, a held spinlock or an ISR body is non-preemptible, and every stack slot has a not-present guard page: [`kernel-stacks-and-preemption.md`](kernel-stacks-and-preemption.md).
- **Net concurrency** (1.57.7, S4): the conn table, TX path, loopback queue and UDP listeners are guarded by an IRQ-saved lock chain (`tcp_tab < net_tx < lo_q`, `udp` a sibling leaf); the TCP conn pool is allocated once at boot, so the timer/NIC drain serves passive opens in interrupt context; a claim is the only 0→nonzero slot transition, with a per-slot generation for waiters; CLOSE_WAIT sends and reads to EOF: [`net-concurrency.md`](net-concurrency.md).
- **Socket ownership and loopback** (1.57.7, S5): every TCP connection and UDP listener is owned by a process incarnation (pid + epoch, stamped in the claim; a passive child inherits its listener's); every socket syscall re-derives authority; death releases; an owned dead conn holds its id until closed; `net_wire_frame` is the only wire entry and drops 127/8 / own-address / ≥224 sources, so the TCP gate admits 127/8 and a LOOPBACK-class listener is unreachable from the network; `sock_peer`#106: [`socket-ownership-and-loopback.md`](socket-ownership-and-loopback.md).
- **Blocking waits** (1.57.7, Path 2): a syscall that must wait leaves its CPU in a real BLOCKED state and is woken by its event (sleep_ms, waitpid WAIT_BLOCK, flock, the keyboard read — one reader per line — and the sound waits); keep-current keeps a lone runner, `#44`/`#14` park instead of spinning, the idle step and the 0xE1 reschedule kick hand woken work to halted CPUs at once: [`blocking-waits.md`](blocking-waits.md).
- **Foreground exec** (1.57.7, Path 2 S3b): `execwait`#37 is a blocking wait — the child is an ordinary scheduled IF=1 process and the caller sleeps in the kernel until it exits — and kmain's `run` (the emergency shell, kybernet's `/bin/agnsh`, post-scheduler selftests) launches a scheduled child the same way; no ring-3 code runs IF=0 after the scheduler starts (INV-FG-1), a waiter's `proc_fgwait` cell keeps its child's slot until the status is read (INV-FG-2), and the out-of-band `exec_and_wait` is boot-only: [`foreground-exec.md`](foreground-exec.md).
- **Clocks**: `uptime_us`#95 (1.56.18) is the calibrated TSC, readable with interrupts off; `uptime_ms`#40 rides the same TSC since 1.57.7 (BSP-tick-driven, freezing under `IF=0`, only where calibration refused). Which clock is valid when, the calibration reference (the ACPI PM timer since 1.57.6; the 100 Hz tick and the log timebase too since 1.57.7), and why −1 from #95 is permanent once ring 3 runs: [`kernel-clocks.md`](kernel-clocks.md).
- **The working directory** (1.57.18): every process has a cwd — a normalized absolute path string, inherited at birth and seeded from a valid `PWD=` on `#43`/`#37` — and every path a syscall takes enters through ONE ingress (`sc_path_take`) that copies it and resolves a relative one against the cwd, lexically (`..` crosses mount boundaries), never truncated; `chdir`#112 / `getcwd`#113: [`working-directory.md`](working-directory.md).

## Networking

PCI bus enumeration discovers the NIC: **VirtIO-Net** (QEMU, legacy PCI + virtqueues) or the **r8169** Realtek RTL8111/8168/8169 GbE driver (real iron, RX/TX descriptor rings, iron-validated on archaemenid). On top: Ethernet frames with ARP for address resolution, IPv4 for routing, UDP and TCP for transport. TCP supports connect, send, recv, close with a SYN/ACK/FIN state machine plus listen/accept server primitives. A **DHCP client** acquires a lease (DISCOVER → OFFER → REQUEST → ACK), iron-verified at 1.32.9.

## Block I/O & filesystems

A tag-based **block layer** (`kernel/core/block.cyr`) dispatches to five backends — `BLK_NVME`, `BLK_AHCI` (SATA), `BLK_USB` (USB Mass Storage, BBB+SCSI), `BLK_VIRTIO`, `BLK_RAM` — with NVMe taking primary when present. **GPT** parses the partition table (CRC32 validation + backup-header recovery + type-GUID classification). Filesystems are mounted partition-aware and support **read and write**: ext2/ext4 (1.33.x WRITE arc — create/write/truncate, persist-across-reboot), FAT12/16/32 and exFAT (1.34.x FAT-family arc — LFN, cluster allocator, directory growth, overwrite/truncate/delete). An ESP-write safety guard refuses FAT/exFAT mutation on an ESP-type partition so the boot ESP can't be clobbered; `fatfs_init` prefers a non-ESP FAT data partition over the boot ESP (1.40.13).

The VFS is **mount-routed** (1.40.13): a `{prefix → backend}` registry with a longest-prefix resolver (`vfs_mount_init` / `vfs_resolve_mount` / the `vfs_*_on` dispatchers) lets **ext2 own `/`, FAT live at `/mnt/fat`, and exFAT at `/mnt/exfat` all at once** — every verb resolves an absolute path to its owning backend, rather than routing by a single `ext2_active` flag. This was the load-bearing half of the 1.39.x generic-write lift: without it the shell could not reach FAT/exFAT on any box where ext2 was mounted at `/` (every real boot). The 1.39.x lift itself reached the write/dir verbs across FAT32 + exFAT via the generic per-FS `vfs_*_on` dispatch.

**FAT/exFAT content-write reaches the syscall ABI** (1.41.7) via the `VFS_SEC_WFILE` write-fd: `open(7)` with write access (`AO_WRONLY`/`AO_RDWR`) on a FAT/exFAT mount returns a write-back fd that buffers content and flushes the whole file to the backend on `close` (`vfs_write_on` → `fatfs_write_file` / `exfat_write_file`). Before this, `vfs_write` was ext2-only, so a userland program could not write a FAT/exFAT volume. The fd is backed by a static pool of four 4 KB buffers. ⭐ **1.58.0:** the content's length and its state belong to the BUFFER, not to the fd entry, because entries are copied (into a child, by `fork`, by a redirect); a buffer is written out whenever a copy is closed or its process dies, and freed when no fd slot anywhere names it (`vfs_sec_wfile_put`, the rule of `pipe_buf_put`). An `AO_APPEND` fd's buffer holds only the bytes written through it, and `vfs_sec_wfile_append` puts them after what the file holds at that moment, under `fs_lock`. The 4 KB limit covers the whole file. A **read** fd (`VFS_SEC_RFILE`) streams: it names the file's directory entry and finds it again on every read (`fatfs_rd_entry` / `exfat_rd_entry`).

⛔ **What a filesystem reads off a disk is somebody else's word (1.58.0).** Every sector and block address goes through one test against the volume's end, which is the partition's end when the superblock claims more: `ext2_blk_ok`, `fat_vol_ok`, `exfat_vol_ok`. The mount cuts the cluster count to what the partition and the FAT hold; ext2 mounts read-only when a group is larger than its one-block bitmap and refuses an inode or descriptor size its buffers do not fit; ZFS refuses a block whose length is not its dnode's, and a dnode larger than the buffer it is read into. An exFAT directory is named by a **handle** (`exfat_dir_handle`: its first cluster, and how many follow it when its entry says NoFatChain), and one that grows says so in its own entry (`exfat_dir_grow`). The ext4 journal is replayed as the ring it is, and ends at the first transaction whose sequence number is not the next one (`ext2_jbd2_replay_one_tx`). Gates: `append-smoke.sh`, `fs-hostile-smoke.sh`, `zfs-smoke.sh`'s `zfs-hostile` line.

## GPU / Compute

PCI enumeration discovers the AMD **Cezanne** integrated GPU (`1002:1638` — **gfx90c**, GCN5 / Vega compute ISA + DCN 2.1 display) and maps its **BAR5** MMIO register aperture (512 KB) uncacheable (`gpu_probe`, `kernel/core/gpu.cyr`). This is the **1.54.x sovereign-compute arc**: the kernel drives the GPU as a first-class compute device with **no amdgpu / ROCm / HIP** — every sequence is re-derived from open AMD sources (LLVM AMDGPU for the gfx90c ISA, the gfx9 register headers, cross-checked against tinygrad's MEC reverse-engineering) and re-emitted as sovereign register writes, PM4 packets, and hand-assembled shader bytes. The subsystem is **iron-only** — QEMU emulates no AMD GFX/DCN — and a **clean no-op on any box without an AMD GPU** (a non-AMD VGA with no BAR5 is reported and skipped). It runs from `main.cyr` after the HDA audio probe.

The bring-up ladder, each bite its own cut and iron-validated on **archaemenid** (Beelink SER, Ryzen 7 5800H):

- **F0 — PCI probe + register map** (1.54.0): find `1002:1638`, map BAR5 UC, dump the GC/GMC/DCN identity registers. The Renoir/gfx9 base-segment offset tables live in `kernel/core/gpu_regs.cyr` (absolute DWORD index = `base_segment[IP] + offset`; hardcoded, no IP-discovery walk).
- **C0 / C1 — firmware load + engine start** (1.54.1–.7): the firmware-reality check found **CASE B** — the CP/MEC/RLC microcode is **not** BIOS-resident, so agnos drives the **PSP** firmware-load handshake itself. Over the PSP GPCOM ring it issues `SETUP_TMR`, loads `RLC_G` (the first sovereign-loaded firmware on the GPU — the PSP validates AMD's signature), then the full 5/5 CP + MEC ucode set, and un-halts the engines (`RLC_CNTL` up, `CP_ME_CNTL` / `CP_MEC_CNTL` halts cleared) → **CASE A: the compute engine is running**.
- **C2 — GPUVM + compute dispatch** (1.54.8–.16): the GMC probe found **GART = ABSENT**, so the design addresses a compute arena in the **UMA carveout via the BIOS FB aperture with ZERO page tables** (`VM_CONTEXT0` stays disabled — the VM-fault-storm CPU-wedge is designed out). Then: GMC armed (L2 datapath on, `0x1FFC` fault-net) → a compute queue mapped on MEC1/pipe0/queue0 via direct HQD programming → the first PM4 packet **fetched** (`fault=0` proved the FB-aperture translation held with no GART) → a `WRITE_DATA` fence whose MEC memory write is **CPU-visible** (**GPU→CPU coherence proven**) → **C2f (1.54.16): the first hand-assembled gfx90c compute shader RAN on the shader cores and the CPU read its `global_store_dword` result back** — the first sovereign compute-shader execution on agnos.
- **C2g — rosnet matmul on the cores (the crown, in progress)**: scaling to real parallel compute (multi-thread dispatch → kernargs → ALU/reduction loop → a rosnet matmul that is bit-correct vs the CPU reference), then **C2h** — a ring-3 `gpu_*` compute syscall band (mabda's agnos backend). No GPU syscall row exists yet.

**Firmware posture**: agnos ships and accepts the AMD-signed compute microcode (`renoir_*`) exactly like CPU microcode — hardware-required, vendor-signed, PSP-validated. Sovereignty lives **above** the microcode (no vendor driver, no KFD/DRM ABI — the kernel grows for the native ML-on-GPU workload, not to mimic Linux). The claim is precise: *"sovereign except the vendor microcode"* — never "blob-free GPU compute."

Driver: [`kernel/core/gpu.cyr`](../../kernel/core/gpu.cyr) + [`kernel/core/gpu_regs.cyr`](../../kernel/core/gpu_regs.cyr). Full detail: [`docs/development/planning/gpu.md`](development/planning/gpu.md) (bite ladder + risks) and the agnosticos session handoff [`docs/development/planning/gpu.md`](development/planning/gpu.md) (code map + hard-won learnings).
