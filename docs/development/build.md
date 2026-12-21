# Building AGNOS

> **TL;DR**: `./scripts/build.sh` produces `build/agnos` (x86_64 ELF64 multiboot2 kernel for the gnoboot Path-C handoff). Optional gates `KTEST=1` and `XHCI_VERBOSE=1` opt into developmental output that's off by default in production.
>
> Toolchain pin: see `cyrius.cyml` (`cyrius = "..."`) for the current version. The build script invokes `~/.cyrius/bin/cyrius` (the wrapper, not `cycc` directly). Wrapper auto-resolves the pin. The kernel compiles from `kernel/`, which has no manifest, so the pin is enforced by `build.sh`'s drift gate, not by the wrapper (state.md § Cyrius pin — 6.6.20 since 1.57.14; `AGNOS_ALLOW_PIN_DRIFT=1` for a deliberate off-pin A/B). Sibling font data is folded in from `KASHI_DIR` / `REKHA_DIR`, falling back to clones of `KASHI_REF` / `REKHA_REF` (kashi 1.1.1, rekha 1.0.0 since 1.57.14).

---

## Quick start

```sh
# Default x86_64 production build
./scripts/build.sh

# Output: build/agnos (multiboot2 ELF64, entry = 0x1000A8)
# Boot via gnoboot + OVMF (QEMU) or install-usb.sh (iron) — Path C handoff.
```

```sh
# Aarch64 cross-build (Linux-protocol kernel, no multiboot)
./scripts/build.sh --aarch64

# Output: build/agnos-aarch64
# Boot: qemu-system-aarch64 -M virt -cpu cortex-a57 -kernel build/agnos-aarch64 ...
```

The script:

1. Resolves the cyrius toolchain (`$CYRIUS_HOME/bin/cyrius`, defaulting to `~/.cyrius/bin/cyrius`).
2. Prepends source-side defines (`ARCH_X86_64`, `ELF64_KERNEL`, plus any opt-in flags below) to a temporary copy of `kernel/agnos.cyr`.
3. Sets the cyrius-backend env (`CYRIUS_ELF64_KERNEL=1` for x86_64) so the compiler selects the right emit path.
4. Runs `cyrius build --no-deps`, producing the kernel binary in `build/`.
5. Validates the ELF + multiboot header (Python sanity check on EI_CLASS, multiboot magic, entry point).

Both source-side defines and backend env vars must be in lockstep — they gate different layers (source-level `#ifdef` vs cyrius-backend emit mode).

---

## Build flags

The architecture + ELF64 flags are mandatory and set by the script automatically. The rest are opt-in development gates set via env var (all default-off; production boots stay lean).

| Flag | Defined where | Default | Effect |
|---|---|---|---|
| `ARCH_X86_64` | source-side (prepended) | on (auto, x86_64 build) | Includes the x86_64 platform code path |
| `ARCH_AARCH64` | source-side (prepended) | on (auto, `--aarch64` build) | Includes the aarch64 platform code path |
| `ELF64_KERNEL` | source-side (prepended) | on (auto, x86_64) | Selects the 64-bit entry shim (Path C handoff via gnoboot). Paired with `CYRIUS_ELF64_KERNEL=1` (backend gate) |
| **`KTEST`** | source-side (prepended, env-driven) | **off** | Compiles in the boot-time in-kernel self-tests (Syscall test, Context Switch test — two kthreads, Scheduler test, VFS/initrd test incl. the test initrd at `0x6000`, Userland Exec test — a ring-3 child that must exit 42) and the NVMe write round-trips (since 1.57.12 run after the NVMe registration, at an LBA window outside the disk's GPT and every partition — `gpt_scratch_lbas_on`, LBAs 34..42 on `ktest.sh`'s disk — saved first and restored after; they were LBA 5 and LBAs 20.., inside the entry array). Run with `KTEST=1 sh scripts/ktest.sh` (372/372 at 1.57.12 — it stalled after `Syscall write works!` before), which also scores every self-test's PASS line (13) and the disk's first MiB; sweep row `1.57.12 ktest` runs it at `-smp 1` and `-smp 4` (`scripts/smoke/ktest-smoke.sh`). Off in production so iron boots don't carry test spam or disk writes |
| **`XHCI_VERBOSE`** | source-side (prepended, env-driven) | **off** | Compiles in xhci developmental debug output: `cmd_submit#` trb-tracking, `evt#` event trace, `drained N events`, `PP=1 asserted bitmap=`, `CRCR.CRR / ERSTSZ / IMAN / ERDP_lo` readback, `enable_slot entry idx=`. High-level confirmation lines (`halted, reset clean`, `dev_notifications enabled`, `controller running, HCH=0, ERDP=`, port-connected, error cases) are unconditional regardless of this flag |
| **`AHCI_RW_DEMO`** | source-side (prepended, env-driven) | **off** | Compiles in the AHCI boot-time sentinel write + read-back round-trip on the lowest-numbered initialized SATA port, after its block-layer registration. Since 1.57.12 the sector is saved first and written back (verified) after, and on a GPT disk it is one outside the GPT and every partition (`gpt_scratch_lbas_on`; LBA 5 on a disk with no GPT); until then it was LBA 5 — GPT entries 12-15 — and the sentinel stayed, which broke the partition-array CRC. Default-off because it still WRITES the disk. The always-on `ahci_read_demo` (LBA 0 readback, no writes) provides Phase-4-DMA validation on iron without the write hazard. Enable for QEMU smoke (`AHCI_RW_DEMO=1 ./scripts/build.sh`) or known-scratch drives only |
| **`MSC_RW_DEMO`** | source-side (prepended, env-driven) | **off** | Compiles in the USB Mass Storage boot-time sentinel write + read-back round-trip on `msc_first_slot` (first MSC-BBB device that completes Phase 1-3). Since 1.57.12 the sector is saved first and written back (verified) after, and on a GPT stick it is one outside the GPT and every partition (`gpt_scratch_lbas_on`); LBA 100 on a stick with no GPT (as before — on an MBR stick that is the post-MBR gap a GRUB core.img lives in, which is why the restore matters). Default-off because it still WRITES the device. The always-on `msc_read_demo` (LBA 0 readback, no writes) provides Phase-4-DMA validation on iron without the write hazard. Enable for QEMU smoke (`MSC_RW_DEMO=1 ./scripts/build.sh`) or known-scratch USB devices only |
| **`MSC_SHORT_INJECT`** | source-side (prepended, env-driven) | **off** | Fault injection for the USB Mass Storage short-data-phase reject (1.56.52): `msc_bbb_exec` records an IN data phase 64 bytes shorter than asked, so `msc_read_lba` must refuse READ(10) with `msc: READ(10) short data phase …` (both counts + the device residue). No well-behaved QEMU device can produce a short phase, so this is the only way the reject path runs. Used by `scripts/smoke/msc-short-smoke.sh` (arm 1; arm 2 is the plain control; since 1.57.9 both arms run at `-smp 1` and `-smp 4` — `MSC_SHORT_SMP`, default `1 4` — each asserting `smp: cpus online: N`). Test-only; never production |
| **`MSC_CDB_CANARY`** | source-side (prepended, env-driven) | **off** | 1.57.7 test instrument for the 16-byte SCSI CDB buffers: each of msc.cyr's seven CDB builders gets an address-taken `cdb_canary` immediately before `cdb_buf` (the slot a too-small buffer overflows into), and `msc_cdb_canary_run` (main.cyr, BSP, before the APs) drives all seven against the stick and prints `msc-cdb: PASS sites=7 clobbered=0`, plus a WRITE(10)+SYNC+READ(10) round-trip at LBA 100 as its control — so it WRITES, like `MSC_RW_DEMO`: QEMU scratch sticks only. About +3.3 KB. Used by `scripts/smoke/msc-cdb-smoke.sh` (RED `clobbered=7` on the old `[2]` code, GREEN on `[16]`), which also asserts the instrument is absent from the plain build. Never combined with another flag (6 of 16 `#define`s). Test-only; never production |
| **`MSC_BOUNCE_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.9 test instrument for the USB Mass Storage block-layer bounce (issue 2026-09-25-msc-puts-the-caller-buffer-in-a-data-trb): `msc_bounce_selftest` (`msc.cyr`, called from `main.cyr` after the MSC demos, BSP, before the APs) drives `msc_blk_read` into a **kmalloc** block, `msc_blk_read_sectors(16)` into an unaligned **direct-map** buffer (two bounce chunks) and `msc_blk_write` x8 from an unaligned direct-map buffer, each checked against the phys-taking reference `msc_read_lba`/`msc_write_lba`, plus a **.bss control** row (identity VA == phys, green on the old code too). Prints `msc-bounce: <row> PASS` or `FAIL err=<0/1> bad=<bytes>`, then `msc-bounce: PASS rows=4` and `msc-bounce: done`. **WRITES** sectors 200..224, like `MSC_RW_DEMO`: QEMU scratch sticks only. Built together with `MSC_RW_DEMO` (7 of 16 `#define`s). Used by `scripts/smoke/msc-cdb-smoke.sh` boot P at `-smp 1` and `-smp 4`. RED on the pre-fix `msc_blk_*` (the caller pointer in the TRB): `A err=0 bad=512`, `B err=0 bad=8192`, `C err=0 bad=4080`, D PASS. The smoke also asserts that the plain build does not contain it. Test-only; never production |
| **`NVME_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.8 NVMe **late-completion** fault injection (`core/nvme.cyr` `nvme_late_selftest`, called from `main.cyr` right after NVMe bring-up, pre-scheduler): a read polled with a ZERO budget makes its completion LATE, then `nvmest: shift` (16 reads of stamped LBAs exact + no CQ entry left over — RED on the pre-1.57.8 poll: wrong data, `CID mismatch`, the CQ one behind), `nvmest: reuse` (a late read into the bounce scratch, then a write through the same scratch reads back intact — RED without the pre-copy `nvme_io_settle`), `nvmest: admin` (1.57.9: two admin IDENTIFYs polled out of order — the stray is discarded by CID, one `nvme: admin stray CID` line, no admin CQE left over; RED on the pre-1.57.9 admin poll, which returned the first CQE), `nvmest: lost` (a completion that never comes: the I/O fails, `CSTS.RDY=0`, `nvme_io_ready=0`); terminal line `nvmest: done`. **DESTRUCTIVE** (writes 8 LBAs at `nsze/2`) and it **leaves NVMe disabled** for the rest of the boot: QEMU scratch disks only. Gated by `scripts/sweep.sh` → `scripts/smoke/nvme-late-smoke.sh` (-smp 1 + -smp 4; the disk is throttled to 100 IOPS so the late DMA really is late). Test-only; never production |
| **`AHCI_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.9 AHCI **timed-out-command** fault injection (`core/ahci.cyr` `ahci_late_selftest`, called from `main.cyr` right after `ahci_register_block_dev`, pre-scheduler): a READ issued through `ahci_issue_rw_n` with a ZERO poll budget is still running when the poll gives up, so the §6.2.2.1 recovery (`ahci_port_recover`) must stop the port's engine before the issue path returns. `ahcist: reuse` (8x: the caller stamps the timed-out read's page at once; 50 ms later the stamp is intact — RED on the pre-1.57.9 abandon, which returned with PxCI set and let the DMA land on the stamp), `ahcist: shift` (16 reads of stamped LBAs + a FLUSH exact after a timed-out read), `ahcist: tfes` (a read past capacity fails with a PxIS error and the next read is exact with the port idle — RED on the stale-`PxTFD.ERR` poll), `ahcist: bounce` (1.57.10: `ahci_blk_read` into a kmalloc block, `ahci_blk_read_sectors(16)` into an unaligned direct-map buffer and `ahci_blk_write` x8 from one, each checked against the phys reference primitives, plus a `.bss` control: rows `bounce-kmalloc`/`-sectors`/`-write`/`-bss` — RED on the pre-1.57.10 block layer, which put the caller's pointer in the PRDT: `bad=512`/`8192`/`4080`, `bss` PASS), `ahcist: lost` (`ahci_test_stuck` makes the engine report it will not stop: COMRESET, GHC.HR, every port offline, the next I/O fails at once); terminal line `ahcist: done`. **DESTRUCTIVE** (writes sectors at capacity/2 of the SATA disk) and it **leaves AHCI offline** for the rest of the boot: QEMU scratch disks only. Gated by `scripts/sweep.sh` → `scripts/smoke/ahci-late-smoke.sh` (-smp 1 + -smp 4; the SATA disk is throttled to 100 IOPS and the selftest fills the throttle bucket before each injection, so the timed-out read really is late). See docs/architecture/ahci-command-recovery.md. Test-only; never production |
| **`DMA_SHADOW_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.8 DMA CPU-pointer gate (`core/selftests.cyr` `dma_shadow_selftest`, after init): builds a CR3 whose PD[2..127] — the whole pmm identity window [4 MB, 256 MB) — all map ONE 2 MB region of 0xA5 (what a ring-3 PT_LOAD over that window does), then, IF=0 under it, runs single-sector + 8-sector + FLUSH on virtio-blk, NVMe and AHCI, NVMe's 24-sector PRP-list path and two HDA verbs. `dmash: shadow PASS` is the self-check (the identity VA of a pmm page reads the shadow, its direct-map alias the real page); `dmash: virtio/nvme/nvme-prp/ahci/hda PASS` each RED on a driver that still dereferences a pmm page's phys; 1.57.9 (CPUVA) adds the CPU-only pmm buffers, checked ACROSS the CR3 switch: `dmash: fb PASS` (fb_putc paints a glyph in a unique ink under the shadow; back on the kernel CR3 the `fb_shadow` cell must equal the FB cell), `dmash: ramdisk PASS` (needs `RAMDISK_ENABLE`: a sector written on the kernel CR3 reads back under the shadow and vice versa), and `dmash: window PASS dirty=0` (no arm stored through an identity VA — the 0xA5 region is untouched). terminal line `dmash: done`. **DESTRUCTIVE** (virtio/AHCI sectors 64..95, NVMe from `nsze/2`): QEMU scratch disks only. Gated by `scripts/sweep.sh` (built `DMA_SHADOW_SELFTEST=1 RAMDISK_ENABLE=1`; the smoke refuses any other flag set) → `scripts/smoke/dma-shadow-smoke.sh` (static `*_phys`-dereference grep over the four drivers + iommu/ramdisk/fb_console, the `*_kva`-from-the-direct-map grep, the fb_shadow_init-after-the-switch grep; -smp 1 + -smp 4). See docs/architecture/dma-cpu-pointers.md. Test-only; never production |
| **`XHCI_SHADOW_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.8 test for the DMA-pointer class (issue 2026-09-25-dma-cpu-pointers-still-use-identity-vas, xHCI half): `xhci_shadow_selftest` (msc.cyr; main.cyr after the MSC read demo, BSP, before the APs) builds a fresh address space whose whole pool window PD[2..127] maps ONE 2 MB junk region, and under it — interrupts off, nothing printed — drives a No-Op command, an EP0 GET_DESCRIPTOR, an MSC READ(10) of LBA 0 and a keyboard TRB arm + report fold; back on CR3 0x1000 it requires each result byte-exact and the junk region untouched, printing `xshadow: PASS`. Needs a usb-kbd AND a usb-storage stick seeded `MSCLBA0!` (else `xshadow: VOID`). Read-only on the stick. Used by `scripts/smoke/xhci-shadow-smoke.sh` (-smp 1 + 4), which also asserts the instrument is absent from the plain build. Test-only; never production |
| **`DEVHARD_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.58.0 test instrument: the drivers against a hostile or odd device or firmware table (`devhard_selftest`, selftests.cyr; main.cyr after the USB selftests, BSP, before the APs). 15 arms: an EP0 STALL, the EP0 ring wrap, a bulk STALL, an LBA past 2^32, `hid_poll` landing inside a disk command (`dh_steal`), a rollover report, a Babble, wMaxPacketSize 0xFFFF, the slot tables, a late HDA response (`dh_hda_late`), a 4Kn IDENTIFY, an XSDT entry that points nowhere. Needs a usb-kbd, a usb-storage SCRATCH stick and an HDA codec (else `devhard: VOID`). Used by `scripts/smoke/dev-hostile-smoke.sh` (-smp 1 + 4), which also boots the plain kernel with hostile USB / NVMe / virtio-blk devices. Test-only; never production |
| **`VTD_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.10 VT-d gate (`arch/x86_64/iommu.cyr` `vtd_selftest`; main.cyr just before `iommu_boot_report`, after DHCP): with translation ON, on an NVMe controller — **blocked**: IDENTIFY CONTROLLER aimed at a fresh 2 MB region nothing granted must leave the page untouched and the unit must RECORD the fault against the NVMe's bus:dev.fn at that page (a write); **grant**: `iommu_register_dma` after TE must write exactly one new leaf and take exactly the invalidation Caching Mode needs (CM=1: one PSI, or DSI without PSI; CM=0: none, a WBF only on RWBF hardware); **allowed**: the same IDENTIFY into the granted page must succeed byte-identical to the driver's own IDENTIFY page, no fault. Lines `vtdst: blocked / grant / allowed PASS`, `vtdst: PASS`, terminal `vtdst: done` (`vtdst: SKIP` when translation is off or there is no NVMe). Causes ONE deliberate DMAR fault and drains it itself. Used by `scripts/smoke/vtd-smoke.sh` (sweep row; the smoke builds this flag itself, boots q35 + `-device intel-iommu,intremap=off` at -smp 1 caching-mode=on aw-bits=39 and -smp 4 caching-mode=off aw-bits=48, and asserts the instrument is absent from the plain build). See docs/architecture/dma-cpu-pointers.md § "VT-d: the grant model". 1.57.13 adds arm D, **qi recovery** (the queue only): a type-0 descriptor must raise IQE and be recovered (`vtdst: qi recovery … PASS`; `SKIP` on the register interface), and the smoke boots a third and fourth time (AR, BR) with `VTD_REGISTER_INV`. The 1.57.13 review adds arm E, **own structures** (the root / context / SL tables and the queue pages all lie in an own 2 MB chunk no grant can open; `iommu_map_2mb` and `iommu_register_dma` refuse it — the latter the boot's ONE deliberate refused grant, `refused=1`), and arm F, **qi stall** (the queue only: a wait held back from the unit stalls the queue, is handed over late and settles; `stall=1`). Test-only; never production |
| **`VTD_REGISTER_INV`** | source-side (prepended, env-driven) | **off** | 1.57.13: `iommu.cyr` never enables VT-d queued invalidation (`iommu_qi_forbid = 1`), so the REGISTER interface — the fallback a unit without ECAP.QI gets — is booted on QEMU, whose unit always offers QI. Prints `iommu: queued invalidation OFF - forced by VTD_REGISTER_INV (test build): register interface`; the unit line ends `inv=register`. Used by `scripts/smoke/vtd-smoke.sh` boots AR and BR (built with `VTD_SELFTEST=1`). Test-only; never production |
| **`HID_MOUSE_DEFER_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.8 gate for issue 2026-09-25-hid-mouse-reports-share-one-buffer: `hid_mouse_defer_selftest` (hid.cyr; main.cyr after the MSC read demo, BSP, before the APs, MSI-X armed) drains once, then masks interrupts and holds `hid_poll_lock`, prints `hidmdf: window open`, waits (<= 30 s) for four posted mouse Transfer Events, runs ONE `hid_poll` and requires dx 5, dy 7, the left press seen and the button released, printing `hidmdf: PASS`. Needs a usb-mouse (else `hidmdf: VOID`) and a harness that injects `mouse_move 5 0`, `mouse_move 0 7`, `mouse_button 1`, `mouse_button 0` over the QEMU monitor. Used by `scripts/smoke/hid-mouse-deferred-smoke.sh` (-smp 1 + 4), which also asserts the instrument is absent from the plain build. Test-only; never production |
| **`RAMDISK_ENABLE`** | source-side (prepended, env-driven) | **off** | Compiles in the RAM-disk block backend (`kernel/core/ramdisk.cyr`). At boot, preallocates 64 pages (256 KB) from `pmm_alloc` — reached only through their direct-map pointers since 1.57.9 (`ramdisk_page_kva[]`; the block path runs under the caller's CR3) — and registers as the lowest-priority block backend — takes the slot only when no other backend (NVMe / AHCI / USB-MS / VirtIO) holds it. Useful as a development substrate for filesystem work without iron and as a regression target for the block-dispatch policy. Default-off because the 256 KB allocation eats ~18% of archaemenid's post-boot pmm budget (~354 free pages); production boots stay lean. To resize, edit `RAMDISK_NPAGES_DEFAULT` in `ramdisk.cyr` (capped at 128 = 512 KB by `RAMDISK_NPAGES_MAX` until the pmm budget audit reports >1024 free pages post-boot). Multi-source convergent design (OpenBSD `rd.c` MINIROOTSIZE pattern + NetBSD `md.c` MD_KMEM_ALLOCATED preallocation) — see `agnosticos/docs/development/prior-art/ramdisk-virtio-modern-prior-art.md` § 3 |
| **`NET_VERBOSE`** | source-side (prepended, env-driven) | **off** | Compiles in boot net diagnostics: the 1.1.1.1:80 outbound-TCP smoke + the r8169 silicon tally readback. Gated out of production at 1.32.8 once the r8169 unicast-RX arc reached CONNECTED — the per-burn diagnostics it accreted are developmental noise, not validation signal |
| **`DHCP_STATIC_IP`** | source-side (prepended, env-driven) | **off** | Skips the wire-DHCP exchange in `dhcp_init` (`core/net_dhcp.cyr`) and takes `net_ip`/`net_gateway`/`net_netmask` from the `DHCP_STATIC_*_VAL` constants at the top of that file (192.168.1.42/24 via 192.168.1.1); prints `dhcp: STATIC ip=…`. The arm has existed since 1.32.4 (item 9, the escape plan for networking validation without a DHCP server) — but `build.sh` emitted no `#define` for it until **1.57.5**, so it was unreachable through the build script for 25 minors. Not gated by any smoke; a QEMU user-net boot has a DHCP server, so the arm is for iron on a DHCP-less segment. |
| **`EXT2_WRITE_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time ext2/ext4 **write** self-test (1.33.x WRITE arc): create / write / truncate / unlink against the mounted ext2/4 FS, with `e2fsck -fn` as the host-side oracle on the resulting image |
| **`EXT2_EXTENT_WRITE_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time ext4 **extent-tree** write self-test (1.37.x): depth-2 extent-tree growth + append + cross-boot skip-if-present, `e2fsck -fn` clean. Gated by `scripts/smoke/ext-extent-smoke.sh` |
| **`EXEC_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **exec-from-disk** self-test (1.40.x exec arc, `core/main.cyr`): the kernel hand-builds a minimal static ELF64 (`write(1,"EXEC-DISK-OK\n",13)` then `exit(42)`), writes it to ext2 (`/prog`, plus `/bin/prog2` + `/bin/argv` at 1.40.x close), then `run`s it through `elf_load_from_file` → `exec_and_wait` (RING 3, SYSCALL/SYSRET/iretq). Also exercises `proc_reap` (the `reap: slot reclaim OK (pc stable)` + `reap: 6x AS+page cycle, free stable OK` no-leak assertions). ⭐ **1.57.7 (S3b):** the two `execwait`#37 callers `/bin/exwv` and `/bin/envprop` are written pre-scheduler but RUN right after `sched_active = 1` (#37 is a blocking wait and answers -1 before the scheduler); exec-smoke counts `run: exit 90` ≥ 2, reads envprop's OWN result (the first `run: exit` after `exec: running /bin/envprop` must be 81 — a bare `grep -q` for 81 could be satisfied by another program) and counts `exec: rsp0 restored` ≥ 2. Gated by `scripts/smoke/exec-smoke.sh` / `scripts/sweep.sh` on `EXEC-DISK-OK` + `run: exit 42` + `e2fsck -fn` clean |
| **`BLK_WRITE_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.53.10 ring-3 raw block WRITE-path + capability-gate proof: `main.cyr` runs `/bin/blkwr` from the ext2 root, then `/bin/blkleak` (arms the raw-write gate and exits without closing), then `/bin/blkwr` again — both blkwr runs must exit 96, which proves the unarmed `blk_write#78` refusal, the armed write + readback at a scratch LBA in the disk's unallocated tail, and the exit-disarm of `blk_rw_armed` (1.57.1). Runs on the BSP before interrupts, the scheduler and the APs. Used by `scripts/smoke/blk-write-smoke.sh` (not a sweep row), which since 1.57.9 boots the flagged kernel from a copy and leaves `build/agnos` plain, goes through `qemu_dwell_kernel` (a firmware VOID exits 2, never 1) and takes `BLK_WRITE_SMP` (default `1`). Test-only; never production |
| **`FS_SYSCALL_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **FS-syscall** self-test (1.41.3, `core/main.cyr`): drives all nine 1.41.3 FS syscalls (`getdents`/`unlink`/`rename`/`link`/`stat` + the real `mkdir`/`rmdir`/`sync` + mount-routed `open`) through `ksyscall` with a `pmm_alloc_2mb` user-range scratch and verifies the side effects on disk. Emits `fssys: ALL PASS`. Gated by `scripts/sweep.sh` → `scripts/smoke/fssys-smoke.sh` **since 1.57.5** (6 assertions: the serial verdict, no per-step FAIL, boot reaches the shell, and the on-disk half — host `debugfs` finds the seed file and NOT `/fss`, `e2fsck -fn` clean). ⛔ This cell said "gated by `scripts/sweep.sh`" from 1.41.3 while no sweep row, smoke or harness set the flag; four 3-arg `ksyscall` calls therefore left the build un-buildable from cyrius 6.5.1 (arity became a hard error) until 1.57.5 fixed them. A documented gate that nothing runs is the failure mode; the row is the fix. |
| **`SYSCALL_HARDEN_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **syscall-ingress hardening** self-test (1.41.6, `core/main.cyr`): regression-locks the 1.41.5 security fixes by driving the rejection paths through `ksyscall` — the `is_user_range`/`is_user_ptr` 1 GB user-VA ceiling, epoll_ctl/epoll_wait/timerfd_settime fd type-confusion rejection (+ the watched-fd out-of-range bound), signalfd, and the ext2 256-byte basename rejection. First regression coverage for the epoll/timerfd/signalfd syscalls. Emits `shsys: ALL PASS`; gated by `scripts/sweep.sh` |
| **`FATFS_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time FAT **read** self-test (1.34.x): mount the FAT12/16/32 volume + cluster-chain read + directory listing |
| **`FATFS_WRITE_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time FAT **write** self-test (1.34.x): create / multi-cluster write / overwrite / truncate / delete / LFN; `fsck.fat -n` + `mtools` as the host-side oracle |
| **`EXFAT_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time exFAT **read** self-test (1.34.1): mount + typed dir-set read + multi-cluster chain read |
| **`ZFS_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **read-only ZFS** walk (1.57.11, `core/zfs.cyr` `zfs_selftest`, called from `core/main.cyr` after `vfs_mount_init`): every grafted directory, symlink and regular file of the imported pool, each file read in full through the `read`#5 path and SHA-256'd; per-object lines go to the serial port only (`zfs-walk: D/L/F …`, the framebuffer scroll would cost ~0.2 s a line). Gated by `scripts/sweep.sh` → `scripts/smoke/zfs-smoke.sh`: seven OpenZFS-built pools (`scripts/tool/zfs-fixture.sh`, a FreeBSD 15.1 guest), each walk diffed EXACTLY against the guest's manifest by `scripts/smoke/lib/zfs-manifest-diff.py`. Test-only; never production |
| **`ZFS_WRITE_SELFTEST`** | source-side (prepended, env-driven) | **off** | The ZFS **writer's** mount-time self-test (1.57.12, `core/zfs_write.cyr`): every metaslab replayed strictly at mount and the allocator state dumped to serial (`zfs-wms` / `zfs-wlog` / `zfs-wpool` / `zfs-wzil` / `zfs-wds`), diffed by `scripts/smoke/zfs-smoke.sh` against a host replay (`scripts/smoke/lib/zfs-wms-check.py`); and the in-memory exercises (`zfs-wb3:` lines — the writer's code run on each rw pool's real state, every change undone and the pool left byte-identical). Gated by `scripts/sweep.sh` → `zfs-smoke.sh` (`ZFS_SELFTEST=1 ZFS_WRITE_SELFTEST=1`). Writes nothing. Test-only |
| **`ZFS_WRITE_OPS`** | source-side (prepended, env-driven) | **off** | The ZFS writer's **op list** (1.57.12, `core/zfs_write.cyr` `zfs_wtest`, from `core/main.cyr` right before the `ZFS_SELFTEST` walk): on every rw pool whose name is `agnos*` (the fixture's), the ub-only commit, null txgs, dataset COWs, creates, file data, removals and renames, fat ZAPs, snapshotted datasets, log hygiene, policy B and — with `\boot\cmdline` `zfs_cut=[CLASS:]N` — the crash cut; each op read back from the device; deterministic uberblock timestamps (byte-reproducible images); a read-only pool must refuse every op. Gated by `scripts/sweep.sh` → `scripts/smoke/zfs-write-smoke.sh` (built `ZFS_SELFTEST=1 ZFS_WRITE_SELFTEST=1 ZFS_WRITE_OPS=1`), which has OpenZFS judge the pools in a FreeBSD guest. ⛔ **WRITES TO THE POOL** — a test-image flag, never an iron build |
| **`EXFAT_WRITE_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time exFAT **write** self-test (1.34.1+): dir-set create (SetChecksum + NameHash) / bitmap-allocator content write / overwrite / truncate / delete / root extension / Unicode names; `fsck.exfat -n` as the host-side oracle |
| **`FAT_ALLOW_ESP_WRITE`** | source-side (prepended, env-driven) | **off** | Overrides the ESP-write safety guard (1.34.6). By default FAT/exFAT refuse writes to a partition whose GPT type-GUID is the EFI System Partition, so the boot ESP can't be clobbered. This flag lifts that refusal for QEMU FAT/exFAT **test images** whose backing partition happens to carry an ESP-type GUID. **Never** set this on real boot media |
| **`DNS_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time DNS stub self-test (1.35.x): prints the DHCP-captured resolver (option 6), runs a hermetic RFC 1035 compression-pointer parse (`dns: parse PASS`), and attempts a live SLIRP lookup. Gated by `scripts/smoke/dns-smoke.sh` |
| **`ICMP_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time ICMP echo self-test (1.35.x): hermetic checksum self-verify (`icmp: build PASS`) + a best-effort gateway ping, plus the 1.57.7 S6 arms `icmp: slots` (per-process reply slots) and `icmp: wake` (WK_ICMP); terminal line `icmp: selftest done`. Gated by `scripts/sweep.sh` → `scripts/smoke/icmp-smoke.sh` (-smp 1 + -smp 4) since 1.57.7 |
| **`TCP_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time hermetic TCP self-test: the 1.35.1 B1-B4 arms (`ring/retx/mss/wnd`) plus the 1.57.7 S4 arms `locks`, `lo-inplace`, `txslots`, `claim`, `gen`, `syncap`, `eof`, `halfclose`, and the 1.57.7 S6 arms `rebase`, `tickretx`, `ticklo`, `wndopen`, `persist`, `partack`, `wndstale`, `ackwake`, `rstwake`, `legacyif`, `finretx`, `finboth`, `orphan`, `connfail`, `stall` (the whole block runs between `net_tick_pause()`/`net_tick_resume()`); terminal line `tcp: selftest done`. Gated by `scripts/sweep.sh` → `scripts/smoke/tcp-smoke.sh` (-smp 1 + -smp 4) since 1.57.7 |
| **`TCP_LISTEN_SMOKE`** | source-side (prepended, env-driven) | **off** | Boot-time persistent HTTP server on :8080 (handshake → accept → send → close, served forever). Scenario 1 (accept-one) gated by `scripts/sweep.sh` → `scripts/smoke/tcp-listen-smoke.sh` since 1.57.7; scenario 2 deleted (it grepped a line the persistent server never prints) |
| **`LOOPBACK_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time loopback (lo) self-test: UDP to 127.0.0.1, ICMP + TCP to our own net_ip, socket-as-VFS-fd, epoll readiness incl. `lo: close-wait ready` (1.57.7); terminal line `lo: selftest done` at every exit. Gated by `scripts/sweep.sh` → `scripts/smoke/loopback-smoke.sh` since 1.57.7 (no new flag: build.sh already emitted it) |
| **`TCP_ADDR_SELFTEST`** | source-side (prepended, env-driven) | **off** | 1.57.7 S5: IF=0 boot arms for the wire martian filter, the 127/8 + net_ip TCP destination gate, lo-only listeners, owner stamp / inherit / auth / epoch-aware release (TCP + UDP), held CLOSED slots and the passive-reserve count, dup 4-tuple, the gen snapshot witness, local address, sock_peer encoding, VFS_SOCK non-owner guards, the accept owner filter (`tcpaddr:` / `udpown:` lines). Gated by `scripts/sweep.sh` → `scripts/smoke/sock-owner-smoke.sh` (boot A, which also refuses to boot an image over the image-layout bound, 0x3D0000 since 1.57.11). See docs/architecture/socket-ownership-and-loopback.md |
| **`NTP_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time SNTP parse self-test (1.35.x): hermetic transmit-timestamp → Unix-epoch + UTC breakdown (`ntp: parse PASS`). Gated by `scripts/smoke/ntp-smoke.sh` |
| **`MMAP_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time anonymous-mmap allocator self-test (1.35.3): hermetic 2 MB-contiguous `pmm_alloc_2mb`/`pmm_free_2mb` alloc/free/count + mmap length-rounding (`mmap: pmm2mb PASS`, `munmap: pmm-reuse PASS`). Gated by `scripts/smoke/mmap-smoke.sh` |
| **`RTC_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time RTC boot-clock self-test (1.35.5): hermetic `civil_to_unix` anchors + BCD decode + a live-bounded CMOS read (`rtc: clock PASS`). Gated by `scripts/smoke/rtc-smoke.sh` |
| **`HARDENING_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time net-arc-close hardening self-test (1.35.7): hermetic `ip_safe_payload_len` ingress-clamp table (`hardening: ip-clamp PASS`). Gated by `scripts/smoke/hardening-smoke.sh` |
| **`JBD2_TX_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time jbd2 transaction self-test (1.38.x journaling arc): the three positive begin/log/commit paths + three negative-path error responses, plus a real commit at 1.38.5+. Gated by `scripts/smoke/jbd2-tx-smoke.sh` |
| **`JBD2_WP_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time jbd2 **write-path** self-test (1.38.x): end-to-end read-FS-block → log → commit → `ext2_sync`, leaving the FS byte-identical so the host `e2fsck` sees `VALID_FS`. Gated by `scripts/smoke/jbd2-writepath-smoke.sh` |
| **`JBD2_INT_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time jbd2 **integration** self-test (1.38.x): a real `commit_tx` against the mounted journal (CSUM_V2/V3 at 1.38.10+), `COMMITTED seq=N … journal clean`. Gated by `scripts/jbd2-int-smoke.sh` |
| **`JBD2_CRASH_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time jbd2 **crash-recovery** self-test (1.38.x): 100 commits with `rdtsc` busy-waits (~3 s window) for a host-driven mid-cycle SIGKILL, then replay-to-clean on the next boot; progress markers every 25 iterations. Gated by `scripts/smoke/jbd2-crash-smoke.sh` |
| **`JBD2_LOGDUMP`** | source-side (prepended, env-driven) | **off** | Diagnostic jbd2 journal log-walk dump (descriptor/commit/revoke trace). Developmental visibility only — not a pass/fail gate |
| **`JBD2_NO_REPLAY`** | source-side (prepended, env-driven) | **off** | Regression-escape gate (added 1.38.x): suppresses journal replay at mount so a smoke can inspect the pre-replay on-disk state. Test-only |
| **`KLUG_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time klug **log-ring** self-test (1.42.x sysinfo/klug group): re-emits the captured boot-log ring between `KLUG-DUMP-BEGIN`/`KLUG-DUMP-END` markers so a smoke can confirm the boot log was unified into the klug ring (backing `klug` syscall #36). Validated inline (no dedicated smoke script). QEMU-validated, iron-pending |
| **`FB_ANSI_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **ANSI/CSI/SGR parser** self-test (1.43.1): feeds escape sequences through `fb_ansi_feed()` and asserts the resulting colour/cursor state (deterministic, no pixel inspection), emitting one `fb-ansi: PASS/FAIL <case>` line per check to serial. Gated by `scripts/smoke/fb-ansi-smoke.sh` |
| **`FB_ANSI_VISUAL`** | source-side (prepended, env-driven) | **off** | Companion to `FB_ANSI_SELFTEST` (1.43.1): paints colour swatches through the real render path then **halts** (does not continue boot) so a QEMU screendump can capture them. Visual diagnostic, not a pass/fail gate; see `scripts/tool/fb-ansi-screendump.sh` |
| **`DOOM_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **DOOM render smoke** (1.43.x — the first real userland app): runs the seeded `/bin/doom` ELF from the ext2 root in ring 3, rendering to the framebuffer via `fbinfo` #38 / `blit` #39 and pacing via `uptime_ms` #40 / `sleep_ms` #41; the boot intentionally parks here while DOOM renders. Gated by `scripts/smoke/doom-smoke.sh` (live-framebuffer screendump). **IRON-COMPLETE** — burn 1439 plays DOOM in-game on real Zen, keyboard-driven (`kbscan` #42) |
| **`THREAD_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **preemptive kernel-thread** self-test (1.44.0, opening bite of the multi-threading arc): two `kthread_create`'d threads tight-loop bumping their own counters and never yield — if both advance, the timer preempted + round-robined them on the shared kernel AS; then verifies the `preempt_disable()` gate freezes the counters (`thr: preempt OK` / `thr: gate held`). Gated by `scripts/sweep.sh` → `scripts/smoke/thread-smoke.sh`, which boots **-smp 1 then -smp 4** in one invocation, banner-gated (1.57.7 S3d; `SMOKE_SMP=N` keeps one boot). ⛔ Until 1.57.6 a `-smp 4` boot of this flag stopped dead after `smp: cpus online: 4`: the three AP idles each took one of the four kthread slots, so the two test threads left APs 2–3 with no idle at all (AP idles take no kthread slot now), and the gate check assumed one CPU (it now pins both threads to the BSP first). QEMU-validated, iron-pending |
| **`RING3_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **preemptive ring-3** self-test (1.44.4+): spawns two ring-3 procs, each with its OWN per-process CR3 + IF=1, running the same getpid-SYSCALL + counter-increment loop — two advancing counters prove the scheduler round-robins ring-3↔ring-3 across distinct CR3s, per-proc address-space isolation, and a preemptible ring-3 proc can SYSCALL safely (1.44.5 two procs · 1.44.6 syscalls · later bites add concurrent exec + real ELF spawn). Gated by `scripts/sweep.sh` → `scripts/smoke/ring3-smoke.sh`, which boots **-smp 1 then -smp 4** (1.57.7 S3d; `ring3: yield OK` now measures the `#44` park). QEMU-validated, iron-pending |
| **`NBREAD_SELFTEST`** | source-side (prepended, env-driven) | **off** | The **non-blocking cooked-line read** self-test (1.44.x; `core/main.cyr` `nbread_selftest`, pre-scheduler, kmain): scancodes injected into `kb_buf` — no input → `-2`, a partial `hi` → `-3` with the accumulator at 2, Enter → the 3-byte line — and (1.57.7 S3d) the completed line RELEASES the cooked keyboard line (`nbread: line released OK`; NB-OWN held it only while the partial line lived). Gated by `scripts/sweep.sh` → `scripts/smoke/nbread-smoke.sh` (banner-gated since 1.57.7; it had no row before). |
| **`KSTACK_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **per-process kernel stack** self-test (1.57.6, Path 2 step S3.3; `core/main.cyr` + the hook block in `core/sched.cyr` + `kstack_paint` in `core/proc.cyr`). Four hand-assembled ring-3 probes with DISTINCT user RSPs, callee-saved sentinels and XMM loop `pause#14(KST_MAGIC, mode, salt)` and check the SYSRET frame; mode 1 opens a 25 ms CPL0 preemption window inside the syscall (switched out mid-flight, resumed on another CPU at `-smp 4`), then: a `console_lock` holder at IF=1 against a ring-3 writer (the S3.2 preempt-disabling locks), a retire-while-running + respawn STORM (slot reuse vs the deferred `on_cpu` release), a NOT-READY child run by `kernel_run_child_keep` (1.57.7 S3b; kmain BLOCKED in state 6 — it was `exec_and_wait`, kmain's stale slot) that parks five times in state 6 (the `sched_next` nothing-ready fallback must answer the idle), the timer ISR body's preempt count, the region-7 guard-page table walk, and a paint high-water per probe. Every verdict is a `kstack:` line; `kst_tail_delay` (0) is the mutation knob that widens the switch tail. Gated by `scripts/sweep.sh` → `scripts/smoke/kstack-smoke.sh` (builds its own kernel; boots `-smp 1` then `-smp 4`, KVM when `/dev/kvm` is writable). S3-fix (1.57.6) added a `-smp 4` **fence** phase (a LIVE probe's departing CPU is held in its switch tail; the other CPUs must find it READY-but-fenced and never switch it in — mutation M-A1 goes RED there with no tail delay) and coverage floors (`storm`/`fence` print `VOID`, not OK, below held >= 4; the smoke re-boots a coverage VOID). It implies the derived `KSTACK_HW` define, so it costs **two** of the 11 flag slots. ⭐ **1.57.7 (S3c, S3.4) added** the voluntary-switch and wait/wake phases on fresh probes of the same payload (its mode word selects the hook): **block/wake** (mode 2: 36 real `wq_arm`/`wq_sleep` timed waits that must time out, with salt-derived locals and the per-PROCESS a4 intact — mutation M-S1), **ping-pong** (mode 3: two probes hand a turn through `wq_wake` across a preemptible gap; a lost wakeup shows as a 5 s watchdog — M-C6), **pause window** (mode 5: `ksyscall(14)`'s designated CPL0 preempt point must switch the caller out ≥ 5 times — M-C16), the **fallback's real wait** (each mode-4 park is followed by one `wq_arm`+`wq_sleep`; `wq=` must equal the park count), **resched gate DPL0** (a ring-3 `int 0xE0` must #GP, exit 141 — M-C4), **spurious 0xE0** (a self-IPI on 0xE0 is EOI'd and the timer keeps ticking — M-C9), **isr clac** (AC sampled clear in ISR bodies that interrupted a stac window + every non-default IDT gate begins with `0F 01 CA` — M-C7/M-C7b) and **preempt rmw** (`-smp 4`: two migrating kthreads hammer `mmap_lock`; every CPU's preempt count must return to 0 — M-A5). See `docs/architecture/kernel-stacks-and-preemption.md` and `blocking-waits.md` |
| **`KSTACK_HW`** | source-side (prepended, env-driven; also DERIVED from `KSTACK_SELFTEST`) | **off** | Per-process kernel-stack **high-water measurement** (1.57.6 S3-fix; `core/proc.cyr`). Paints every per-process kernel stack with 0x6B when its slot is handed out (`kstack_paint`) and, at every reap (both doors, after the off-CPU fence) and every slot hand-out, scans all painted slots and prints one lock-free COM1 line whenever the deepest one grows: `kstack-hw: max=0x... of 0xf000 usable, slot=N name=...` (a LOWER bound — a frame that never writes its low locals leaves paint under it). Build it into any workload (`KSTACK_HW=1 sh scripts/smoke/spawn-smoke.sh`, `KSTACK_HW=1 EXEC_SELFTEST=1 EXT2_WRITE_SELFTEST=1 sh scripts/build.sh` + `exec-smoke.sh`, a `KSTACK_HW=1` plain build under the `scripts/harness/` runs) to measure its deepest syscall + interrupt nest against the 60 KB budget. A measurement, not a gate: no sweep row. Measured at 1.57.6: max 0x11F0 (4,592 B, agnsh under pipe-stream) of 0xF000. Skipped in a `BOOTCR3_KEEP_GNOBOOT_CR3` build (no direct map). ⭐ 1.57.12: it ALSO paints the **BSP boot stack** (`boot_shim.cyr` `bsp_boot_stack`, 64 KB of image `.bss`, no guard page — its lowest 8 KB is the always-on canary red zone, which the paint skips) at kmain entry (`bsp_stack_paint`, main.cyr) and every scan reports its high-water mark too: `kstack-hw: bsp boot stack max=0x... of 0xe000 usable` (works in the KEEP build as well). Measured at 1.57.12 through kstack-smoke: 0x638 (`-smp 1`) / 0x688 (`-smp 4`). |
| **`FORK_SELFTEST`** | source-side (prepended, env-driven) | **off** | `fork`#96 end to end FROM RING 3 (1.56.54; `core/main.cyr` `fork_disk_selftest`, deliberately AFTER `sched_active = 1`). `/bin/forker` (`tests/fork/forker.cyr`) forks, and both sides report: the child resumes at the parent's post-SYSCALL RIP on the parent's stack (`FORK-CHILD`, and since 1.57.7 `FORK-CHILD-RSP-WRONG` if its RSP differs from the parent's), with `rax` 0 and a private copy; the parent reaps it with wait-any, then a two-child phase (`FORK-MULTI-*`). ⭐ **1.57.7 (S3c, S3.4): two arms** — the forker runs SCHEDULED (kmain marks it READY: an IF=1 parent) and then in the FOREGROUND (`run /bin/forker`: an `exec_and_wait` child, an IF=0 parent that now yields with `sched_yield`#44 between its waitpid polls); the phase-1 child prints `FORKER-CHILD-IF=1` (sys_fork forces IF in the child's RFLAGS) or `=0` (mutation M-C12). Gated by `scripts/sweep.sh` → `scripts/smoke/fork-smoke.sh` (builds its own kernel and the forker; every marker twice, `FORKER-CHILD-IF=0` denied; boots **-smp 1 then -smp 4**, banner-gated, since 1.57.7 S3d). |
| **`TSC_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **TSC / `uptime_us`#95** self-test (1.56.18; widened 1.57.6, `core/main.cyr`): right after `tsc_calibrate`, the gpu/hda accessor arms, `tsc_ticks_selftest` (the live-tick tier against the calibration, plus one live window with a 25 ms `IF=0` stall that the lost-tick test must reject), five synthetic `pred-tsc:` arms for the pure lost-tick / agreement predicates, and the ring-3 `/bin/tscp` probe that exits 1 iff `#95` advanced with interrupts off. **1.57.7 (S1b)** adds `tick_rate_selftest` (`tickrate:` — in a halted window, 200 ticks against the ACPI PM timer: #40 within 3%, the median tick period 10 ms within 1%, and #40 advancing across a 200 ms `IF=0` busy window), `acpi_fadt_reset_selftest` (`acpi-fadt:` — 3 FADT-purity arms, via the selftest-only `acpi_rsdp_suppress` knob) and, after the AP wake, `ap_tick_rate_selftest` (`ap-tickrate:` — the lowest AP's tick 10 ms within 3%). Gated by `scripts/sweep.sh` → `scripts/smoke/tsc-smoke.sh` **since 1.57.6** (it had no sweep row and, at 1.57.5, was RED and its boot hung after the probe); since 1.57.7 one run boots the matrix q35 -smp 1, q35 -smp 4 and pc -smp 1 (`TSC_BOOTS` overrides) and scores T1-T10 (early PM probe = late decode, PM-measured reload, tick rate, klog 1%, FADT purity, AP tick, #40 under IF=0) on each. `TSC_QUOTA=<pct>` is the manual CPU-quota reproduction (A/B: calibration within 2%, LAPIC reload within 1%). See `docs/architecture/kernel-clocks.md` |
| **`SPAWN_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time **spawn** self-test (1.57.6, `core/selftests.cyr`, after the proc-table bootstrap so a hand-allocated slot is not pid 0): `elf_load_from_file`'s distinct codes (-4 missing / a directory, -5 not an ELF / < 64 B); `spawn_path`#43's refusal codes for 11 argument kinds with BOTH spawn arms (#62 redirect, CH_ENDOW endowment incl. its PTY flag) cleared after each; `execwait`#37's refusals clearing them; the #62 op set (replace / REDIR_ADD / re-point / cap 4 / REDIR_CLEAR); CH_ENDOW(-1) and CH_CLOSE disarms; placement re-checking owner + channel epoch; CLEANFD shaping (global table refused; 0/1/2 + passed fds kept, the parent untouched, the placed endowment fd never overwritten); `sc_argv_blob_ok` + the line-token counter; per-process arm isolation + the slot-recycle reset (and the caller's own slot keeping its arms); the pipe buffer's last-reference lifetime, asserted on the SPECIFIC freed addresses (slab free-list walk, IF=0). Emits `spawnk: ALL PASS` + `spawnk: done`. Gated by `scripts/sweep.sh` → `scripts/smoke/spawn-smoke.sh` (boot A of three; the other two run `tests/spawn` as `/bin/agnsh` on a plain kernel at `-smp 1` and `-smp 4`) |
| **`PIPE_RC_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time pipe-buffer free self-test (1.47.x, `core/main.cyr`): the LAST close of a pipe frees its 4 KB buffer, not the first, and a double close is a no-op (`piperc: buffer FREED OK`, `piperc: double-close safe`). ⛔ It had NO runner from 1.47.x until **1.57.6**, when `spawn-smoke.sh` started building boot A with it — and the owner-only free it was written for turned out to be a ring-3 use-after-free (see `docs/architecture/spawn-and-fd-lifetime.md`). |
| **`EXEC_REDIRECT_SELFTEST`** | source-side (prepended, env-driven) | **off** | Boot-time `exec_redirect`#62 self-test (1.46.x; `#43` half 1.56.39; multi-pair 1.57.6, `core/main.cyr`): a redirected fd's writes reach the pipe (`redir: capture OK`), a redirected fd 0 reads from a pipe (`redir: stdin-pipe OK`), two pairs `(20 <- w)` + REDIR_ADD `(21 <- 20)` both captured in order (`redir: multi capture OK`), and — ⭐ 1.57.7 (S3b), applied into a SCRATCH CHILD's private table the way `#37` does it now, with no restore — the parent's table untouched (`redir: parent table untouched OK`); `spawn_fd_shape` refuses the global table / rewrites only a child's private copy. Gated by `scripts/sweep.sh` → `scripts/smoke/exec-redirect-smoke.sh` **since 1.57.6** (it had no row before). |

⛔ **At most 11 of these per build.** The cyrius preprocessor holds 16 `#define`/flag entries and stops with "too many preprocessor #define/flag entries (max 16)" (`../cyrius/src/frontend/lex_pp.cyr`). A kernel build already spends 5: three cycc built-ins (`CYRIUS_ARCH_X86`, `CYRIUS_TARGET_LINUX`, `CYRIUS_HAS_VAL_SIMD_PARAMS`) plus `ARCH_X86_64` and `ELF64_KERNEL` from `build.sh`. Derived defines (`ATOM_TX_ANY`, `MODESET_AUDIO_ARMS`) count too, and `CYRIUS_POISON` takes one more.

### Enabling the gates

```sh
# Run the boot-time kernel self-tests
KTEST=1 ./scripts/build.sh

# Get the xhci developmental trace
XHCI_VERBOSE=1 ./scripts/build.sh

# Compile in the AHCI sentinel write demo (writes and restores one LBA; QEMU smoke only — see notes)
AHCI_RW_DEMO=1 ./scripts/build.sh

# Compile in the USB MS sentinel write demo (writes and restores one LBA; QEMU smoke or scratch device only)
MSC_RW_DEMO=1 ./scripts/build.sh

# Compile in the RAM-disk block backend (256 KB preallocated at boot)
RAMDISK_ENABLE=1 ./scripts/build.sh

# Boot-time filesystem write self-tests (paired with the QEMU smoke harnesses)
FATFS_WRITE_SELFTEST=1 ./scripts/build.sh        # scripts/smoke/fat-write-smoke.sh
EXFAT_WRITE_SELFTEST=1 FAT_ALLOW_ESP_WRITE=1 ./scripts/build.sh   # scripts/smoke/exfat-write-smoke.sh on an ESP-typed test image

# Full developmental output
KTEST=1 XHCI_VERBOSE=1 ./scripts/build.sh
```

### Why prepend instead of `cyrius build -D`?

The cyrius wrapper's `-D` flag defines a macro at the top-level entry file only — it **does not propagate into nested `#ifdef` blocks reached via `include`**. Since `KTEST` is referenced from `kernel/core/main.cyr` (an included file) and `XHCI_VERBOSE` from the xhci files under `kernel/arch/x86_64/usb/` (also included), `-D` alone would silently leave them undefined. The script prepends `#define` lines to a temporary build-tree copy of `agnos.cyr` so the defines are present at the top of the unified preprocessed unit — same workaround the script already uses for `ARCH_X86_64` and `ELF64_KERNEL`.

---

## Build outputs

```
build/agnos              # x86_64 ELF64 multiboot2 kernel (default build)
build/agnos-aarch64      # aarch64 ELF for QEMU virt-machine
build/agnos_x86.cyr      # transient preprocessed source (deleted after build)
build/agnos_arm.cyr      # transient preprocessed source (deleted after build, aarch64)
build/agnos_x86.defs     # transient: the #define lines only (1.57.7; deleted before the compile)
build/image-layout-flag.log   # the image-layout guard's output for the last x86_64 build (1.57.7)
build/agnos.layout-refused    # an image the image guard refused (1.57.7: flag builds; 1.57.12: also a plain one that fails a layout contract) — never boot it
build/agnos.flags             # provenance of build/agnos: flags=… md5=… layout=… (1.57.7 IMG-fix, layout= 1.57.12; smoke_require_image)
build/agnos.compile-stderr.log    # the x86_64 compile's stderr, captured for the placeholder gate and replayed (1.57.13)
build/placeholder-x86.log         # the placeholder gate's output for the last x86_64 build (1.57.13)
build/placeholder-aarch64.log     # … for the last aarch64 build (1.57.13)
build/agnos.placeholder-refused   # an x86_64 image carrying unresolved-call placeholders (1.57.13) — never boot it
build/agnos.lateinit-refused      # an x86_64 image whose compile named a late-replayed global initializer (1.57.14) — never boot it
build/agnos-aarch64.placeholder-refused   # the same, aarch64 (1.57.13)
build/agnos_ktest        # produced by scripts/ktest.sh (separate flow — see below)
```

The validation step at the end of `build.sh` checks:

- `EI_CLASS` byte (1 = ELF32, 2 = ELF64; expects 2 for the default Path-C build)
- Multiboot header magic at the correct file offset (`0xe85250d6` at offset 120 for ELF64+multiboot2)
- Entry point (`0x1000A8` for ELF64, matching what gnoboot jumps to with `RDI = &boot_info`)

A WARN from validation is a structural-mismatch — fix before booting.

**Unresolved-call placeholder gate (1.57.13).** After **every** build, x86_64 and aarch64, `build.sh` runs
`scripts/check/placeholder-check.sh` on the image (x86_64: with the compile's captured stderr). cycc drops an
undefined function from its refusal when the name's first reference sits in a dead function, and emits every call to
it as a placeholder — x86 `ud2; ud2; nop` (with a `warning: undefined function` that does not fail the build), aarch64
`udf #0` (with no warning at all) — so a build can print `OK` over a kernel that traps where the call was; the aarch64
build did, over 103 of them, before 1.57.13. A hit (or the named warning) **refuses** the image — plain or flag build —
moved to `build/agnos.placeholder-refused` / `build/agnos-aarch64.placeholder-refused`, exit 1. The gate is
FAIL-CLOSED: an image it cannot scan (no section table, no executable section, no python3) is refused too (on x86_64
without python3 the layout guard's own rules below apply). On a PASS it prints one `placeholders (<flags | plain>):
PASS: …` line (aarch64: `placeholders: PASS: …`), which `check.sh` gate 39 and `release.yml` require.
⭐ From cyrius **6.6.9** (agnos's pin is 6.7.18 since 1.57.16; 6.7.9 at 1.57.15, 6.6.20 at 1.57.14) the compiler itself refuses that shape on both backends
(`error: refusing to emit binary with 1 reachable undefined function(s)` — measured on a dead-first / live-second probe:
6.6.6 built it rc 0, x86 with a warning and aarch64 silently; 6.6.20 refuses both). The gate stays as the belt: it
scans the IMAGE, and it is the only check on a deliberately off-pin build.

**Late-initializer refusal (1.57.14).** cyrius 6.6.16+ warns once per declaration-zone global whose initializer an x86
`kernel;` build runs AFTER the top-level program (a string literal, a call — anything not a constant; constants and
enum-named initializers are baked into the image). This kernel's program never returns, so such a global reads 0
forever. `build.sh` greps the captured compile stderr for `in a kernel build the initializer of` and **refuses** the
image (moved to `build/agnos.lateinit-refused`, exit 1). Use a constant, an accessor fn (`version.cyr`'s
`agnos_version_str()`), or assign it in the program. The 6.6.20 move dropped the two gvars that tripped it
(`_AGNOS_VERSION`, `kernel_hostname` — nothing read either).

**Image-layout guard (1.57.7; re-based 1.57.12).** After **every** x86_64 build, `build.sh` runs
`scripts/check/image-layout-check.sh` on the image it just wrote: `LOAD end <= 0x400000` — the top of region 1, which
since 1.57.12 holds only the image (the BSP boot stack is a 64 KB `.bss` array, the BSP's TSS.RSP0 is region-7 slot 0)
— plus the shim's stack load decoded from the image (`48 B8 &bsp_boot_stack … 48 05 00 00 01 00 … 48 89 C4`, the array
inside `.bss`), the matching source lines, no fixed region-1 `mov rsp`, the RSP0 sites (`tss_get_cpu_stack` one formula,
the `proc_rsp0_top` fallback `tss_get_cpu_stack(0)`) and the spans main.cyr's boot evidence checks. (1.57.7–1.57.11:
`LOAD end <= 0x390000` / `0x3D0000`, the boot stack's 64 KB budget under its fixed top, and the three boot-stack
immediates agreeing with `BSP_BOOT_TOP`.)
- A build that set **any** flag (any `#define` beyond `ARCH_X86_64` / `ELF64_KERNEL`, derived ones included) that
  FAILs is refused: the gate's output goes to stderr, the image is moved to `build/agnos.layout-refused` (so a
  caller that ignores the status finds no kernel rather than an overlapped one) and `build.sh` exits 1; `sweep.sh`
  scores that row `BUILD FAILED`. A flag build with **no python3** on PATH is refused the same way — an unmeasured
  flag image must not be booted (the multiboot/ELF validation above keeps its soft skip).
- A **plain** build that is only **over the bound** prints the gate's output and a `WARNING: this PLAIN image is over
  the region-1 bound` line on stderr and **keeps** `build/agnos`, so check.sh gate 34 still builds and scores it; its
  provenance record says `layout=over-bound`, which `smoke_require_image` refuses. CI (`ci.yml`, `release.yml`) runs
  the gate itself after its plain build, since CI does not run check.sh.
- ⭐ 1.57.12 (the second ROOM review): a **plain** build that fails any **other** check — a source/image contract,
  (2)–(10), e.g. a leftover `&NAME` for a ROOM array, which compiles to the address of its 8-byte pointer cell and
  corrupts the `.bss` after it silently — is **refused like a flag build** (`ERROR: this PLAIN image fails a
  source/image CONTRACT …`, moved to `build/agnos.layout-refused`, exit 1); so is a gate that dies without a FAIL line.
  check.sh gate 34 then scores the refused image (its row says `REFUSED:` and prints the gate's FAIL block). Until then
  such a plain image stayed in `build/agnos` with a warning and every plain-image smoke booted it.
- On a PASS it prints one `image-layout (<flags | plain>): PASS: LOAD end …` line.
Why: until 1.57.7 only the plain image was measured, and three flag builds the smokes boot (`RING3_SELFTEST`,
`EDGE_ABI_SELFTEST`, `EXEC+EXT2_WRITE+RING3`) were past the then-bound `0x370000`; a plain image built from rewritten
sources (`bench.sh`, which now gates its bench kernel itself) or with a non-default face was not measured at all.

**Image provenance (1.57.7 IMG-fix).** Every image that survives the guard gets `build/agnos.flags`:
`flags=<the #defines beyond ARCH_X86_64/ELF64_KERNEL>`, `md5=<the image>` and, since 1.57.12, `layout=pass |
over-bound | unmeasured` — the guard's verdict (`bench.sh` rewrites it to `flags=BENCH` / `layout=pass` after gating its
bench kernel itself). Smokes that boot `build/agnos` as found and test the production kernel (agnsh, console-line, ext2,
gpt-geometry, hda, shutdown) call `smoke_require_image build/agnos ""` (`scripts/smoke/lib/qemu-dwell.sh`) and refuse —
exit 1, with the fix named — a flagged image, an image with no record, one whose md5 no longer matches the record, or
(1.57.12) one whose `layout=` is not `pass`. No new flag; no `#define` slot used.

**Weighed-size tripwire (1.57.9).** `scripts/check/weighed-size-check.sh <image>` is the one copy of the size
budget, called by check.sh `binary size` (on `build/agnos`, behind the arity build's fossil guard) and test.sh
`x86 size reasonable` (on `build/agnos_test`). It weighs `SZ − face` (`rekha_face_default_len()`, read live; an
unreadable face FAILs) against **`GRANT = 0x290000` = 2,686,976 B** (1.57.12; `0x260000` at 1.57.11, `0x220000` at
1.57.9). The operator ruled the row "not a hard limit"; the hard limit is the image-layout gate above, and the grant is
derived from it so that gate binds first:
```
LOAD end = 0x100000 + p_memsz,  p_memsz = p_filesz + 64 KB zero-fill,  SZ = p_filesz + 352 B trailer
LOAD end <= 0x400000  <=>  p_filesz <= 0x2F0000  <=>  SZ <= 3,080,544  <=>  SZ - face <= 2,669,724  (the WALL, 1.57.12)
GRANT = 0x290000 = WALL + 17,252
(1.57.8: LOAD end <= 0x390000 <=> SZ - face <= 2,210,972, GRANT 0x220000 — the wall moves with the bound)
```
The helper re-derives the WALL live on every run (`CEIL` parsed from `image-layout-check.sh`, zero-fill and trailer
from the ELF, the face from rekha) and FAILs the row if `GRANT <= WALL`, e.g. after a smaller face or a moved
boot stack, so the size row can never again fire before the physical limit without saying so. Its row prints the
grant, the headroom and the wall. Raise the grant only when the wall moves, by the same arithmetic.
⛔ **For growth this row is REPORT-ONLY** (1.57.9 end review SG-1). With the ordering check holding (`GRANT > WALL`,
the wall computed from the same image), a weighed size at the grant is already past the wall: gate 34 is red first,
on `build/agnos` and on `agnos_test` alike, so the row's "bloat" failure is only ever a second name for the layout
failure. Read the printed headroom/wall line the way Linux reads `scripts/bloat-o-meter` (report, exit 0). What the
row ENFORCES is: the face subtraction is readable, the 50,000-byte floor, and the ordering re-derivation. It is NOT
an early toolchain-codegen-bloat tripwire (the SIZEGATE prior-art note's first idea): any absolute number that fires
before the wall is the inversion the operator ruling removed, and the one prior-art mechanism that catches growth
early without it — Chromium's `android-binary-size` per-change delta against a stored baseline, with an override
footer — needs a baseline check.sh does not keep; out of 1.57.x scope.

---

## Smoke testing

| Script | Purpose | Reads gated output? |
|---|---|---|
| `scripts/ktest.sh` | Runs the dedicated **shell-command** test suite under QEMU. Builds a separate `build/agnos_ktest` binary with `-D TEST` (which gates `include "user/test.cyr"` in `agnos.cyr`), rebuilds a **plain** `build/agnos` before booting that copy (1.57.10, and on every exit path), and greps output for `PASS:` / `FAIL:` / `TOTAL:` lines from the assertion framework. Since 1.57.12 it also requires the kernel's intact-GPT summary line, compares the disk's first MiB before and after the boot, and — when the image was built with `KTEST` — requires the 13 KTEST boot self-test PASS lines and denies their FAIL lines; `KTEST_SMP=N` boots `-smp N`. **Different from the `KTEST` flag** described above — `TEST` enables the shell-side `test` command (assertion framework), `KTEST` enables boot-time inline tests | No (uses its own `TEST` gate) |
| `scripts/test.sh` | Cyrius `check.sh` style structural gate — checks kernel source compiles cleanly for both archs | No |
| `agnosticos/scripts/qemu-fb-smoke.sh` | End-to-end QEMU boot test via gnoboot + OVMF. Default `EXPECT="AGNOS shell"` matches the unconditional kybernet banner — runs cleanly on the default lean build | No |
| `gnoboot/tests/ovmf_smoke.sh` | gnoboot-side smoke; matches the `"gnoboot v<VERSION>"` banner | No |

None of the smoke harnesses depend on `KTEST` or `XHCI_VERBOSE` output being present; the gated lines are developmental noise, not validation signal.

---

## Arc sweep (`scripts/sweep.sh`)

The release sweep: the baseline `check.sh` plus every registered QEMU smoke, one row per smoke, each against the
compile-gated kernel it needs. There were 59 rows at 1.57.9 and 63 at 1.57.10, which added ext2 and blk-write and
split fg into three rows: default, recovery -smp 1 and recovery -smp 4; 71 at 1.57.12 and 73 at 1.57.13
(`sock-send-dl-smoke`, `tty-smoke`); the 1.57.14 pin move adds `sandhi-async-smoke` (74 in that track) — count them with `grep -c '^run_gate "' scripts/sweep.sh`. Each recovery boot is ~6 min, and both
default boots together take ~1 min. Since **1.57.9** the rows run **in parallel**.

```sh
sh scripts/sweep.sh                         # 4 workers (SWEEP_JOBS default)
SWEEP_JOBS=8 sh scripts/sweep.sh            # more workers (each boots its own QEMU; mind RAM and other load)
SWEEP_JOBS=1 sh scripts/sweep.sh            # the serial sweep (no worker copies)
SWEEP_ONLY='tcp|MSC' sh scripts/sweep.sh    # only rows whose label matches the ERE (either mode); exit 3 = clean
SWEEP_KNOWN_RED='pipeline' sh scripts/sweep.sh   # these rows are known red for this run: one attempt, no retry
```

| Variable | Default | Meaning |
|---|---|---|
| `SWEEP_JOBS` | `4` | Worker copies. `1` = serial (the parallel code never runs). Not a positive integer: exit 2. |
| `SWEEP_ONLY` | — | ERE over row labels; a filtered run is never a verdict (exit 3 clean / 1 failed). |
| `SWEEP_KNOWN_RED` | — | ERE over row labels (1.57.10). The matching rows are **known red** for this run. See "Known red" below. |
| `SWEEP_ROW_TIMEOUT` | `1500` | Parallel-phase ceiling per row in seconds (both attempts and the row's build). Expiry is a named FAIL (`ROW TIMEOUT`), then the row gets its serial retry. **1.57.12 (ZFS write design k.134):** a smoke that needs longer declares it in its own header, `# sweep-row-timeout: <s>`, and its row runs under max(`SWEEP_ROW_TIMEOUT`, `<s>`) — a declaration only raises the ceiling (kselftest's per-collection `settings` `timeout=`). `zfs-write-smoke.sh` declares 7200 s (≈ 81 min measured alone). |
| `SWEEP_EXCLUSIVE` | `1` | `0` pools the `exclusive` rows with the rest instead of running them alone afterwards. **On by default by operator ruling (1.57.10).** The two rows' oracles are ratios against wall time, so pooled they measure the host. The cost is about 114 s of tail. |

**A table row** is `run_gate "<label>" "<build env>" "<smoke [args] | CHECK>" ["<group>"] ["<known red>" ["<signature>"]]`
(1.57.10):

- `<build env>` goes to `scripts/build.sh`, never to the smoke.
- The smoke column may carry **arguments**, word-split, for example `fg-smoke.sh --recovery --smp 4`.

**Known red** (1.57.10, operator ruling). A row can be marked red by design (5th argument = the reason), or red on
a filed bug, for one run (`SWEEP_KNOWN_RED`).

- When it fails the known way it gets **one attempt**: neither `gate_exec`'s second attempt nor the parallel sweep's
  serial retry.
- It **stays red**. It is `FAIL` in the summary and the exit code, labelled `(KNOWN RED: <reason>; one attempt, not
  retried)`, and counted on its own `known red …: N` line. 1.57.9's pipeline-smoke retry of a filed agnoshi bug
  cost ~16 min.
- The optional 6th argument is a **signature**, an ERE. The mark holds only when the attempt's log has a `FAIL:`
  line and every `FAIL:` line matches it (pytest `xfail(raises=)`). Any other failure is a new red and gets the
  normal attempts and retry.
- Row 1, `check.sh`, carries the mark with the syscall-ABI gate's two FAIL lines as its signature whenever the
  kernel has minted numbers cyrius's peer does not carry yet: at 1.57.10 (`#106`–`#108`; dropped at 1.57.11 when the
  sweep flagged it stale) and again since 1.57.13 (`#109`–`#111`, filed in cyrius 2026-10-13). A second red gate
  there is therefore never hidden behind the by-design one.
- A marked row that passes is a `PASS` with a stale-mark note. `stale known-red marks: N` is printed so the mark
  gets removed.
- Prior art and departures: `handoff-1.57.10/steps/HAR2-prior-art.md`. It follows pytest-rerunfailures
  `--rerun-except` and xfail. It departs from `KSFT_XFAIL`/TAP `TODO`, which count as a pass, and from Bazel
  `manual`, which hides the target.

**The staged agnos-fs.** The shutdown and pipeline rows seed from `build/rootfs`. Since 1.57.10 the sweep stages
it **when absent** (`smoke_stage_rootfs` in `scripts/smoke/lib/qemu-dwell.sh`, which runs `stage-agnsh.sh` +
`stage-tools.sh` without `--build`). This happens once, in the main tree, before the table, so the worker copies
carry it. `shutdown-smoke.sh` does the same when run standalone. A present rootfs is never re-staged: re-stage by
hand, with `--build` to rebuild the siblings first. The recipe's output is in `build/stage-rootfs.log`.

How a parallel run works (prior art: GNU make `-j`/`-O`, GNU parallel `--keep-order`/`{%}`/`--joblog`,
pytest-xdist `loadgroup`, pytest-rerunfailures, Bazel `exclusive`/`flaky`, CTest `RESOURCE_LOCK`, kselftest timeouts):

1. **Baseline build** once in the main tree (as before), so a kashi/rekha clone-if-absent happens once.
2. **Worker copies.** Worker K is `rsync -a --exclude=/build/ --exclude=/.git --exclude=/tmp/` of the working tree
   into `../.<tree>.sweep.<pid>.w<K>`: the **current** tree, uncommitted and untracked files included, with its own
   `build/`. The one exception is `build/rootfs/`, the staged agnos-fs from `scripts/burn/stage-agnsh.sh` and
   `stage-tools.sh`, which is copied over: it is the only `build/` input a row reads (shutdown-smoke seeds from it). A
   tree without it used to fail that row in both modes; since 1.57.10 the sweep stages it when absent (above). It is
   never copied BACK: the log copy-back excludes `build/rootfs/`. The copies are **siblings** of the tree, so every
   smoke's sibling default (gnoboot, agnoshi, kashi, rekha, naad, cyrius-doom) resolves unchanged; the absolute paths
   are exported too — since 1.57.13 each defaulting through `${SIBLINGS_ROOT:-$ROOT/..}` (from a worktree, `$ROOT/..`
   holds no sibling). Since 1.57.14 EVERY smoke and harness follows that one rule — `${<NAME>_ROOT:-${SIBLINGS_ROOT:-$ROOT/..}/<repo>}`
   in the shell, `sibling("<repo>", "<NAME>_ROOT")` (`scripts/harness/_siblings.py`) in Python — and never builds
   inside a sibling (agnova-install, mishran-audio and vani-tone build from a copy under `build/`, as naad-ring3 has
   since 1.57.13); `check.sh` gate 40 (`scripts/check/smoke-hygiene-check.sh`, over `scripts/smoke`, `scripts/harness`,
   `scripts/tool` and `scripts/probe`) refuses anything else. About 18 MB each.
   ⚠ A worker copy's paths are long (`…/.<tree>.sweep.<pid>.w<K>/build/<smoke>/…`), over the 108-byte UNIX `sun_path`
   for any socket under them: since 1.57.13 every QEMU monitor / VNC socket goes through `smoke_qsock`
   (`scripts/smoke/lib/qemu-dwell.sh`; `scripts/harness/_qsock.py` for the harnesses), which binds it at
   `${XDG_RUNTIME_DIR:-/tmp}/agnos-q.<md5(path)[:12]>/<name>` — only when `lstat` says that name is a real directory of
   this uid with no group / other bits (a symlink, a foreign or 0777 directory, a plain file → `mktemp -d` instead), and
   safe under `set -e`. A new smoke that opens a QEMU socket uses it — since 1.57.14 every harness and every QEMU
   driver under `scripts/tool` / `scripts/probe` does too (the fixed `/tmp/agnos-*.sock` names are gone from all four
   directories), and gate 40 refuses a `unix:` / socket `path=` not bound through a TREE-ROOTED call (the hash is
   per-tree only because the argument names the tree: `smoke_qsock "$WORK/mon.sock"`, never `smoke_qsock "mon.sock"`)
   and any other fixed `/tmp/<name>` (build logs go to the tree's `build/`). `scripts/burn/` and the top-level
   `build.sh` / `test.sh` / `bench.sh` are outside its walk (the gate's header lists what it does not follow).
3. **Placement.** The `check.sh` row runs in the **main** tree, concurrently with the workers (it needs `.git`; no
   worker touches the main `build/`). Every other row belongs to a **group**, the optional 4th `run_gate` argument
   (keyless = a group of one). A group runs on one worker, in table order. Idle workers claim the next group with an
   atomic `mkdir claim.<group>`, longest group first, weighted by the previous runs' `build/sweep-logs/durations.tsv`
   (history kept in `build/sweep-durations.prev.tsv`). Keys at 1.57.9:
   - `hostport`: tcp-listen, tcp-inbound and (since 1.57.14) sandhi-async. Each takes a host port from `bind(0)` and
     closes it before QEMU's `hostfwd` binds it, so the three run in order on one worker.
   - `naad`: the row that wrote a sibling build dir (`../naad/build/naadex`) until 1.57.13; it now builds naadex from a
     copy in its tree's `build/naad-ring3-src/` and only reads the sibling. The key is kept.
   - `waits`: wait-ring3 and wait-kbd both build `tests/waits`.
   - `exclusive`: tsc and kvm-net-boot. Their oracles are ratios against wall time (the tick period within 1–3%;
     the pre-console window within 500 ms of KVM guest time), so under N concurrent QEMUs they measure the host. They
     run alone, serially, in the main tree **after** the parallel phase, exactly as `SWEEP_JOBS=1` runs them.
4. **Results.** Each row leaves its section text and `rc / seconds / worker`. The main process prints the sections in
   **row order**, each followed by `[ran on w<K>, <s>s]` and kept as `build/sweep-logs/<NN>-<label>.parallel.log`.
   Attempt logs keep their names (`<NN>-<label>.attempt<K>.log`) and are written there directly (1.57.10). Each worker's `build/` logs (`*.log*`, `*.txt`,
   `*.out`, screendumps; never disk images) are copied to `build/sweep-logs/w<K>/` before the copy is deleted, and
   paths in the sections are rewritten to point there. Progress prints one line per finished row.
5. **Serial retry, never silent.** A row that FAILS in the parallel phase (build failures included) is re-run once,
   alone, in the main tree, with its usual two attempts, and logged as `<slug>.serial-retry.attempt<K>.log`. If it
   passes, it scores `PASS  <label>  (passed on serial retry; parallel log: …)`. The summary always prints
   `serial-retry passes: N`, even when N is 0. A row that fails again is a FAIL. The `exclusive` rows are not
   retried, because they already ran serially, and neither is a **known red** that failed the known way (1.57.10).
6. **Summary and exit** are unchanged: `SWEEP RESULTS (P passed, F failed)` in row order, `ARC SWEEP: PASS|FAIL`,
   exit 0/1, and `SWEEP_ONLY` exits 3 when clean. A parallel run adds the `serial-retry passes` and `wall clock` lines.
   Both modes print `known red …: N` and `stale known-red marks …: N` (1.57.10), even when they are 0.
7. **Cleanup.** Workers are started with `setsid`. On exit, Ctrl-C (exit 130) or TERM (143), every process in their
   sessions gets TERM, then KILL after 10 s. The session is what reaches QEMU: a smoke's own `timeout` moves it out
   of the process group, but not out of the session. The logs are then copied back, the copies are deleted, and an
   interrupted run rebuilds a plain `build/agnos`.
8. **A controller that dies WITHOUT its traps** (SIGKILL, an OOM kill, a harness hard-kill — 1.57.9 end review
   PSWEEP-R1). Before the fence, a setsid worker outlived it, kept booting QEMU, and — the queue sat at the fixed path
   `build/sweep-queue` — claimed rows of the NEXT run and scored them from its stale copy. Prior art: Linux
   `PR_SET_PDEATHSIG`, pytest-xdist/execnet (a worker exits on channel EOF), GNU parallel `--termseq`, run-scoped
   scratch (xfstests `tmp=/tmp/$$`), the pidfile `kill -0` rule. Now: (a) the queue is **run-scoped**,
   `build/sweep-queue.<pid>`; (b) every worker runs a **lifeline** that polls the controller every 2 s and, when it is
   gone, TERMs the worker's session, KILLs what is left after 10 s and removes the worker copy; workers also re-check
   the controller and the queue before every claim; (c) every run starts with a **reap**: a queue or a
   `../.<tree>.sweep.<pid>.w<K>` copy whose `<pid>` is not a live sweep.sh is a dead run's — its recorded sessions
   are KILLed and the directories removed. Proof: `sh scripts/check/sweep-orphan-test.sh [<sweep.sh>]` (hermetic, no
   QEMU, ~70 s; NOT a check.sh gate — run it when the dispatch, queue or cleanup code changes): SIGKILLs a
   `SWEEP_JOBS=2` controller mid-run, then requires its workers gone within 20 s, a second run scored only by its own
   workers, and nothing of the first run left. RED on the pre-fence sweep.sh (workers alive at 20 s, both copies
   left), GREEN after (workers gone in 3 s); with the lifeline alone removed, the first check goes RED and the reap
   still cleans up.

**Per-row temp dir.** Each parallel row runs with `TMPDIR=<its tree>/build/sweep-tmp`, which is emptied after every
row (Bazel `TEST_TMPDIR`). Several smokes `mktemp -d` an 8–130 MB disk image. Under `/tmp`, a tmpfs with a per-user
quota that every agent on the box shares, a parallel msc-cdb row died on `dd: Disk quota exceeded` (measured
1.57.9). A killed row also leaked its image there, because four smokes create it with no EXIT trap.
The per-attempt log started at a fixed `/tmp/sweep-gate.log`, which collided between workers and between two trees
sweeping at once. 1.57.9 moved it to a per-tree `<tree>/build/sweep-gate.log` scratch file. Since 1.57.10 each
attempt is written straight to `build/sweep-logs/<NN>-<label>.attempt<K>.log`, so there is no scratch file. check.sh's
gate logs moved the same way at 1.57.10, from about 30 fixed `/tmp/*.log` paths to `build/check-logs/`
(`CHECK_LOGS`). Some of them are read back for a verdict: the arity line count, chan-semantics' `PASSED`, and the
host-gpu line counts.
⚠ Timing: parallelism overlaps the sweep's dead air (QEMU dwell, firmware hand-off) rather than removing it, so the
wall clock is bounded by the heaviest group plus the exclusive tail. Leave CPU/RAM for N concurrent QEMUs (≤ 1 GB each).

---

## Architecture / handoff context

| Topic | Reference |
|---|---|
| Path C sovereign-struct handoff (gnoboot → kernel) | `agnosticos/docs/development/path-c-sovereign-uefi.md` |
| Boot info struct layout (`magic 'AGNO'`, `RDI = &boot_info`) | `gnoboot/docs/architecture/001-sovereign-handoff-contract.md` |
| Why GRUB MB2-EFI was retired (Path A dead-end) | `agnosticos/docs/development/prior-art/path-a-elf64-multiboot2.md` |
| Iron bring-up arc on archaemenid (NUC AMD Zen) | `agnosticos/docs/development/iron-nuc-zen-log.md` |

---

## Related repos

- **gnoboot** (`/home/macro/Repos/gnoboot/`): sovereign UEFI bootloader; `CYRIUS_TARGET_EFI=1 cyrius build src/main.cyr build/BOOTX64.EFI` produces the PE32+ EFI Application that loads `build/agnos` from the ESP. Its `CHANGELOG.md` documents the wire-format ABI between gnoboot and the kernel.
- **cyrius** (`/home/macro/Repos/cyrius/`): the toolchain. AGNOS pins a specific version in `cyrius.cyml`; the wrapper at `~/.cyrius/bin/cyrius` honors that pin and dispatches to the right `cycc` snapshot.
