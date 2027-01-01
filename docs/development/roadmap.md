# AGNOS Kernel Roadmap

<!-- TOOLING ANCHOR: scripts/version-bump.sh seds ONLY the version numbers in `> **Current**: vX.Y.Z`
     and `Built with cyrius X.Y.Z`. Delete either anchor and that sed becomes a silent no-op. -->

> **Current**: v1.59.2 — live state (kernel head, cyrius pin, burns, sweeps, sizes) lives in [`state.md`](state.md).

Forward only: an item that ships leaves this file, and [`../../CHANGELOG.md`](../../CHANGELOG.md) carries it. The syscall contract is
[`agnos-userland-abi.md`](agnos-userland-abi.md). GPU and display work is planned in [`planning/gpu.md`](planning/gpu.md) and nowhere else. The ship
milestones (hardware run, self-build loop, founder use, betas) are the agnosticos roadmap's.

*Reviewed 2026-12-21 against the kernel source and the sibling repos.*

---

## Order

The agnosticos ship ladder (operator, 2026-12-10) puts three things next, in this order. The kernel's part of each:

1. **The hardware run.** Every kernel since 1.57.1 is built and gated but has not run on real hardware. The list is [below](#owed-on-hardware).
2. **The self-build loop**: edit the kernel on AGNOS, build it there, install it, reboot into it. The kernel's half is released (`boot_kernel`#116,
   the trial boot). Left here: a native replacement for `scripts/build.sh`, a small Cyrius program that joins the sources, calls the compiler and makes
   the image checks that are python3 today.
3. **thoth and the desktop applications.** No kernel item is known to block them.

| Line | What it is | State |
|---|---|---|
| **1.58.x** | Threads (1.58.0), FAT and exFAT in place (1.58.1), the GPU lock (1.58.2), one GPU wait per 256 rows (1.58.3), a shootdown that waits for a busy CPU (1.58.4). Left: fixes from the hardware run · the native build program (step 2) · the out-of-band exec path · TCP with several segments in flight · the ZFS ownership lock | current |
| **1.59.x** FAE, AGNOS's own executable format | 1.59.0, released 2026-12-28: the kernel loads FAE programs beside ELF ones and checks the hash of each part. Not on hardware. 1.59.1 (2026-12-29) repairs the warm restart instead of what was planned under that number, and 1.59.2 (2026-12-31) sends the Super keys. **Next in the line: a faster hash, with the move to cyrius 6.8.x** (operator, 2026-12-28), so it waits for that move. Also left: the names and addresses `klug` needs on the `fault:` line, and the signature check once sigil has a verify-only bundle. [The design](proposals/2026-12-28-fae-executable-format.md) | **current**, beside what is left of 1.58.x (operator, 2026-12-28; the lines below each moved back by one) |
| **1.60.x** Intel platform (templemount i9) | First deliverable: the **i225-V ethernet driver**. Also the first machine that can test VT-d on a real unit (archaemenid is AMD) | after 1.59.x |
| **1.7x** aarch64 / Pi | Compiles and links, never booted: [the port's starting list](#aarch64-the-ports-starting-list) | after Intel |
| **1.8x** radios | WiFi (firmware, MLME, a WPA2/3 supplicant) and USB Bluetooth (HCI, L2CAP, RFCOMM / GATT). Nothing exists yet, on purpose. To confirm: one cycle or two | — |
| **1.9x** RISC-V | Boards on hand. cyrius's rv64 compiler is the work of its 6.8.x line | cyrius 6.8.x |
| **2.0** | The clean rewrite. The standing rule *grow before refactor* (operator, 2026-10-11) holds until then: no trimming, no dead-code audit | cyrius generics |

`unslotted` below means no release is assigned; confirm with the operator before opening one.

---

## Owed on hardware

One run on archaemenid can cover most of this. Each release's own list is in its CHANGELOG § Closeout.

| Check | What it settles |
|---|---|
| **`gplk iron`** on 1.58.1, then on 1.58.2 or later | Closes the last open issue, [`2026-12-21-gpu-syscalls-have-no-lock-between-cpus`](issues/2026-12-21-gpu-syscalls-have-no-lock-between-cpus.md). Two programs fill their own rectangles in their own colours. Run from agnsh with no compositor; `tests/gpulock` has to be on the image |
| **`/bin/gpucopy`, then the desktop** (1.58.3) | `gpucopy` must exit 95 before any other GPU program runs: its arm C is the only on-hardware check that rows sent back to back keep their order (87 or 88 = they do not). Then aethersafha 0.18.4's `per GPU frame` line gives fill time and fill packets. On 2026-08-22, with one terminal up throughout, a frame took 150.4 ms for about 1,430 rows, 105 µs each; still near 105 µs a packet means the wait was not the cost. Steps: aethersafha `docs/development/burn-card-next.md` §1a |
| **The Super keys** (1.59.2) | bhumi's `input-demo` names usage 227 for the left one and 231 for the right one on the real keyboard |
| **A warm restart** (1.59.1) | `reboot` at the shell, and the next boot reaches the shell. A restart from 1.59.0 or older counts too: it is the new boot that clears the tables |
| **It boots** (1.57.12) | The image now carries the first stack, so only a boot proves the firmware left its span free (`gnoboot: fail @ AP` otherwise). Read the two `boot: … OK` lines; no `PANIC: BSP boot stack red zone` |
| **Waits, switches and deaths** (1.57.6 – 1.58.0) | `int 0xE0` / `0xE1`, the idle park, a death in the timer interrupt, the `#44` / `#108` kicks, threads: on Zen, not TCG |
| **Drivers through the direct map** (1.57.8 – 1.57.10) | xHCI, NVMe, AHCI, HDA, r8169. AHCI port recovery on a real controller. The USB-storage bounce page |
| **ZFS on a real disk** (1.57.11, 1.57.12) | A pool the box's own OpenZFS made and exported: written by agnos, then imported, scrubbed and `zdb -bcc`'d by OpenZFS. How long a commit holds the lock on real NVMe and AHCI |
| **FAT and exFAT in place** (1.58.1) | A real card and a real stick, then the host's fsck |
| **The trial boot** (1.57.20) | The five checks in gnoboot's `2026-12-10-one-kernel-path-and-no-way-back.md` |
| **The mouse**, attached from boot | Its deferred flush (the keyboard half is proven). Whether the composite keyboard's second interface stays silent: press Volume-Up and say so, or the silence means nothing |
| **The HDMI audio descriptor** (1.57.5) | It goes to AZ ordinal `0x28` now, and went to 0 before. `AZ_AUDIO_DESCRIPTOR0` should read back `0x07070701`. HDMI audio itself is parked (operator, 2026-07-31) |

---

## Open

### Processes and programs

| Item | What is left | Target | Waits on |
|---|---|---|---|
| **Threads: what the first cut leaves** | One thread of a process runs in the kernel at a time; one `#37` child per process; one signal mask per process; 48 slots for the machine ([`threads.md`](../architecture/threads.md)). Split the process lock only for a program that shows it matters; hoosh is the first candidate | unslotted | the move to cyrius 6.8.x, which has `#117`–`#120` |
| **Retire the out-of-band exec path** (OQ-11) | `exec_and_wait` and the `kernel_resume` gates still run the boot self-tests before the scheduler starts. Move them to scheduled children and delete the path | 1.58.x | — |
| **Reparenting when a parent dies** (OQ-9) | A supervisor that dies loses its grandchildren. Choose init-adoption or a subreaper, then wire `#4` / `#16` / `#99` to it | unslotted | the choice |
| **Foreground keyboard owner and SIGTTIN** (OQ-10) | Ownership is per line today. Job control wants one foreground owner per terminal and a stop for background readers | unslotted | — |
| **Per-OFD `flock`** | The lock owner is the pid, so a fork child locking an inherited fd waits on its parent, and deadlocks if the parent waits for it (ABI row 59) | unslotted | an open-file layer |
| **argv and env caps** | `#43`'s `SPAWN_F_ARGV` form takes 1,024 bytes; the line form is 127, and env is 1,024 bytes in 16 entries. Real builds exceed them | ark M5 / M6 | — |
| **Directory modes** | `mkdir`#9 takes no mode and there is no `chmod`, so ark makes a 0700 directory 0755 and warns. `open`#7 has its mode since 1.57.18 | unslotted | — |
| **Native sandbox-confinement primitives** | Capability-scoped file reach, syscall reach and resource budget, kernel-enforced; not Landlock or seccomp emulation. kavach reports `not supported` on agnos today. Build it once, with ark's build confinement. It also replaces the raw-disk write gate, a plain constant (`BLK_RW_ARM_MAGIC`) any program can send | unslotted | a workload that needs it |
| **FAE, AGNOS's own executable format** | The loader is in 1.59.0. Left: the signature check; a faster hash (next in the line, with the move to cyrius 6.8.x): 62 MB/s in plain instructions today, so aethersafha launches in 207 ms, 156 as ELF. The CPU's SHA instructions need the vector registers saved first; and the name, build and return addresses on the `fault:` line, so that `klug` can look them up in DUST. Design (accepted 2026-12-28) and stages: [`proposals/2026-12-28-fae-executable-format.md`](proposals/2026-12-28-fae-executable-format.md) | 1.59.x | the signature check waits on a verify-only bundle from sigil |
| **Loader DRY** | `spawn_user_proc` / `elf_load` and `elf_load_from_file` carry near-duplicate stack mapping | unslotted | — |

### Network

| Item | What is left | Target | Waits on |
|---|---|---|---|
| **TCP: several segments in flight** | A sender holds one 1,460-byte segment and pays a round trip for each: invisible on QEMU, the bound on a real network. Needs a send buffer per connection | 1.58.x | — |
| **The 8-slot TCP table** | A server stops at 8 connections (agora is written for 64), and a loopback connection takes two. The reserve slot and two smokes' full-table fixtures move with it | unslotted | — |
| **TCP: a RST when a held FIN slot times out** | Needs to know that the peer had acknowledged | unslotted | — |
| **epoll leftovers** | An unarmed timerfd reads ready (Linux's does not). Records come back in watch order, so a caller passes `max` ≥ its watch count | unslotted | — |
| **IPv6** | None: no ethertype arm, address type, NDP or ICMPv6. Order: demux and a 128-bit address, then ICMPv6 with NDP (v6 has no ARP), then echo beside `#100`. No consumer has asked | unslotted | a consumer |

### Files and disks

| Item | What is left | Target | Waits on |
|---|---|---|---|
| **ZFS ownership lock** | A commit holds `fs_lock` for its whole length (≈ 20 ms on QEMU NVMe, ≈ 80 ms on AHCI, tails to 2.5 s), and every other CPU that wants any filesystem spins. Give ZFS an owner and let waiters sleep; blocking waits exist since 1.57.7. ≈ 25 entries and `smp.cyr`'s re-entry proofs | 1.58.x | — |
| **ZFS sync thread** | An idle process's writes wait for its next ZFS call, close, exit or shutdown | unslotted | a kthread stack (all four taken) |
| **ZFS: what is refused by name** | Mirrors, raidz, dRAID and multi-vdev pools (one device per backend tag) · zstd (reads -1) · skein, edonr, blake3 · ZIL replay, `.zfs` snapshots, log devices, a second pool · forced import · clones with a livelist, bookmarks, spill blocks, a large microzap, normalised names ([`zfs.md`](../architecture/zfs.md)) | unslotted | multi-device: a block layer that lists devices |
| **ext2: orphans across a crash** | A file deleted while open is freed at its last close, from a list in memory: a crash first leaves it for e2fsck. ext4 keeps the list on disk | unslotted | — |
| **ext2 / ext4: growth and speed** | A Linux-made extent file cannot fill a hole and stops at 115,600 extents. A write costs about five device writes a block ([`ext2-block-maps.md`](../architecture/ext2-block-maps.md)). Indexed directories are written safely but searched one block after another | unslotted | — |
| **FAT: one cluster at a time** | `fat_alloc_cluster` never asks for a run, so writes do not combine. The exFAT bitmap scan counts bits a byte at a time | unslotted | a profile |
| **USB disks over 2 TiB** | No READ CAPACITY(16) / READ(16): an error past 2 TiB | unslotted | such a disk |
| **NTFS and squashfs, read only** | Neither exists. Each its own minor | unslotted | — |

### Memory and boot

| Item | What is left | Target | Waits on |
|---|---|---|---|
| **The initramfs from `boot_info`** | gnoboot loads it; the kernel mounts a synthetic image, and only under KTEST. A read-only `.iso` waits on this | unslotted | — |
| **The kernel as a FAE file** | Longer term, after AGNOS's own programs have moved to FAE. First the image is split into code and data (it is one writable, executable segment today, which also blocks the row below); then gnoboot and the install check read FAE; then gnoboot checks its signature. [The design](proposals/2026-12-28-fae-executable-format.md#the-kernel-longer-term) | longer term (operator, 2026-12-28) | programs on FAE; a gnoboot that loads it; cyrius's kernel writer |
| **Write-protect the kernel's `.rodata`** | It is mapped writable. Data landing on it has corrupted it silently before; it should fault | unslotted | — |
| **VT-d grants** | 2 MB grants are never revoked, so a freed page stays reachable by a device; no fault interrupt | unslotted | — |
| **Count CPUs from the MADT** | `smp.cyr` assumes 4 | unslotted | — |
| **RAM above 64 GB** | One 2 MB bitmap covers 64 GB; the rest is capped and logged | unslotted | such a machine |
| **`mmap` follow-ons** | 4 KB pages, file-backed maps, reuse of holes in the arena; no program has yet mapped over 1 GB from ring 3 | unslotted | a consumer |
| **`pmm_alloc_2mb_run`'s 256 MB ceiling** | Nothing needs it since 1.57.9. Lifting it moves the console shadow and the font into the pool `mmap` uses | unslotted | operator call |
| **Recovery shell `run`: ~21 s of kernel time per command** | Even `run /bin/fgc exit 7`. It makes the two recovery rows the longest ordinary rows of the sweep (≈ 380 s each). Not investigated | unslotted (was 1.57.x) | — |
| **fb console full-surface blit** | Every scroll copies the whole 16 MB surface: about 0.19 s on a KVM console. Copy the rows that changed | unslotted | — |

### Devices

| Item | What is left | Target | Waits on |
|---|---|---|---|
| **USB: classes, hot-plug, hubs, isochronous** | In that order. One hardcoded HID match today; a device attached after boot never appears; no hub driver; no isochronous transfers (USB audio and video need them). Hot-plug also fixes the external Blu-ray at cold boot | unslotted; plausibly before the radios (1.8x) | placement |
| **Optical drives** | USB (SCSI MMC) and ATAPI: 2,048-byte sectors | with USB classes | USB classes |
| **Audio capture** | Playback only: `snd_open`#64 has no direction, and input streams are found but never armed | unslotted | a consumer |
| **Battery state: `power_source`#114 answer 2** | Every laptop reads "cannot say". Needs an AML interpreter for `_PSR` / `_BST`, an embedded-controller driver and plug events: a subsystem, planned first | unslotted | a laptop to test on |

### GPU ([`planning/gpu.md`](planning/gpu.md) has the plan)

| Item | What is left | Target | Waits on |
|---|---|---|---|
| **Derive the carveout layout from the card's memory** | Every region is a fixed offset for archaemenid's 3,072 MB. On any other size the audit fails and render targets are refused. Put the render targets at the top and scale the slots; `check-carveout.sh` needs a run-time twin | unslotted | a second GPU to check it |
| **5K and 8K displays** | 58,982,400 and 132,710,400 bytes a frame, over the 32 MB slot. Slot count against slot size is an operator call. Keep the slots uniform: the index is the address | unslotted | the row above |
| **The `#92` op table, and a gate for it** | The ABI doc stops at op `0x08` and reason 20; the kernel ships `0x10` and 29. The lasting fix is a check that compares the two, as `syscall-abi-check.sh` does for numbers | unslotted | — |
| **Sovereign shaders: 19 of 21 to go** | As of 1.56.44: two shaders are rebuilt byte for byte by mabda's encoder, and 13 blobs are checked by nothing. `blend_pk` and the `matmul_*` wait for VOP3P in mabda. `blend_alpha`'s rounding ties are unproven | unslotted | mabda, for four |

### Tests and docs

| Item | What is left | Target | Waits on |
|---|---|---|---|
| **Seven smokes nothing runs** | `blk-ring3`, `ext-extent`, `agnsh-hiram`, `agnova-boot`, `ark-run`, `ark-install`, `aethersafha`: no sweep row, and most score a firmware failure to boot as their own failure | unslotted | — |
| **`docs/doc-health.md` pointers** | Eight name files that moved; fix them and drop the ledger's exclusion from gate 36 | next doc refresh | — |
| **Dead-code audit** | Waived until the rewrite. `CYRIUS_DCE=1` would save 165,280 bytes (measured at 1.57.16, never booted); `build.sh`'s placeholder gate refuses that image today | after 2.0 | the rewrite |

### aarch64: the port's starting list

`build.sh --aarch64` and `test.sh --aarch64` (4/4) pass, and nothing boots the image. Before a first boot:

- **x86 machine code in shared files**: `pmm_spin_lock` / `pmm_spin_unlock` (`xchg`, reached by the first page allocation), `cr3_load`,
  `klug_lock_acquire` and `proc_reap_off_cpu_fence` (`pause`).
- **x86 physical addresses in shared files**: `pmm.cyr` hands out frames from 4 MB and `proc.cyr` puts the stacks at `0xE00000`. On QEMU virt that is
  flash and device memory; RAM starts at `0x40000000`. No `DIRECTMAP_BASE` fixes it: the port needs its own memory map.
- **`arch/aarch64/timer.cyr:12` reads frame padding**, so the timer frequency is always the fallback and `rdtsc()` is 0: no KASLR entropy. Return the
  register directly, and document the register contract.
- **The release stays soft** (operator, 2026-10-13): a failed aarch64 compile is recorded and does not block the x86_64 release until a boot gate exists.

### Owned by other repos

Listed so they are not added here again: installing kernels with `ark` and the whole-system update design (agnosticos) · the server stage, agora and
descent (agnosticos; the kernel's `fork`, wait-any and `sock_peer`#106 are there) · `sit` on agnos (cyrius maps `chdir` since 6.7.22) ·
Linux syscall numbers in jalwa (its issue `2026-08-03-agnos-raw-syscall-wrong-numbers`) · the environment inside a container (stiva) ·
`ai-hwaccel`'s threads (cyrius 6.8.1).

---

## Constraints that bound every item

- **Syscalls 0–120 are allocated; the next free number is #121.** #105 is withdrawn, never to be reused. The `syscall ABI` gate is red by design until
  the pinned cyrius carries `#117`–`#120`. **agnos stays on cyrius 6.7.x until later in the 6.8 line** (operator, 2026-12-28), so the gate stays red and no
  program uses threads until then. Mint a number, never widen a live one: a call passes only the registers it names, so an older caller hands the
  kernel whatever the new one held. No constant before its kernel arm.
- **User memory is 2 MB pages only**: `mmap(4096)` returns 2 MB. Low arena `[0x10000000, 0x3FA00000)`, high arena `[0x2000000000, 0x8000000000)`.
- **48 slots** for processes and threads together, each with a 64 KB kernel stack: 16 in region 7, the rest in a carve-out made at boot
  ([`threads.md`](../architecture/threads.md), [`kernel-stacks-and-preemption.md`](../architecture/kernel-stacks-and-preemption.md)).
- **The kernel image ends at or below `0x400000`**, the last bound this layout allows. Near it, move bulk into the room
  ([`kernel-image-room.md`](../architecture/kernel-image-room.md)).
- **Network**: 8 connections, 8 listeners, a 2,048-byte receive ring. `sock_recv`#49 answers 0 for "nothing yet" and −1 for the end.
- **Audio**: 44,100 or 48,000 Hz, 16-bit stereo; resampling is the program's.
- **Not work, at any horizon**: a POSIX `socket()`, foreign ABIs or Landlock / seccomp / `unshare` emulation in the kernel; `fb_phys` for programs; Apple
  Silicon (Asahi's); GRUB. The recovery shell is permanent. cyrius is changed only by filing an issue there.

## Tried and closed — do not reopen without new evidence

- **Collapsing `proc_count` over every trailing dead slot** (1.44.15, reverted): it took the slot of a process its parent had not waited for, and leaked
  that address space. A slot lasts until its own `waitpid`.
- **SDMA for 2D**: abandoned after six burns; the engine never captured the doorbell. An agnos setup gap, not a hardware limit; resume state in `gpu.md`.
- **A bug in mabda's SGPR count** (2026-08-13): there is none. The two sides declare different reservation policies (`gpu.md`).
- **Provoking a USB endpoint halt on hardware** (operator, 2026-09-21): it cannot be produced on demand. The recovery code stays.
- **`halt` in the recovery shell**: fixed at 1.56.60 after five months in which its smoke passed on output the broken path also printed.

---

*Built with cyrius 6.7.24 · `VERSION` is the single source of truth for the kernel version; `scripts/version-bump.sh` keeps the Current line. When an
item ships, delete its row: the CHANGELOG carries the history. Keep this file under about 200 short lines.*
