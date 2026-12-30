# 2026-12-29 — After a warm restart the kernel panics in xHCI: the last boot's page-table entries are still there

**Status:** ✅ **FIXED in 1.59.1** (2026-12-29), on QEMU. `pt_clear_stale` (`kernel/arch/x86_64/paging.cyr`) clears entries 1 to 511 of the PML4 (0x1000) and the PDPT
(0x2000). It is called twice: by `main.cyr` before the first remap of the boot, and at the top of `pt_init`. **Not run on hardware.**
**Gated by:** `scripts/smoke/warm-restart-smoke.sh` (a sweep row; the harness is `scripts/harness/warm-restart-test.py`), the first gate here that restarts the machine.
**Found on the way:** the framebuffer remap had the same fault earlier in the boot, and there it is not limited to QEMU (below).
Was: 🔴 OPEN. Found by aethersafha, testing that the desktop comes back after "Restart the machine".
**Checked against:** agnos 1.59.0.
**Severity:** in QEMU with `qemu-xhci` a restart never came back up.

## What happened

`reboot` at the shell, or "Restart the machine" on the desktop, resets the machine. The next boot stopped here:

```
[    0.248571] xhci: found at 549755830272, ver=0, 64 slots, 8 ports
[    0.480689] xhci: halted, reset clean
PANIC: kernel page fault (#PF at CPL0) rip=0x000000000014747e cr2=0x0000008000005028 err=0x0000000000000002 -- halting
```

Every time, with no desktop started. After a power-off the same disk booted. `-no-reboot`, which every smoke had, hid it: QEMU ends at the reset.

## Why

`pt_init` wrote `PML4[0]` and `PDPT[0..3]`, and nothing else in those two pages. Its comment said that they "stay cold (= 0) at kernel entry". After a power-on they
are; a warm restart keeps the memory, and with it the last boot's entries.

`vmm_remap_uc_2mb` (`kernel/core/vmm.cyr`) then maps the controller's BAR, which OVMF puts at 512 GB or higher (0x8000004000 under TCG, 0x300000004000 under KVM). It found
the PML4 entry present, took it for a table that this boot made, and edited what is in that page now.

## The same fault in the framebuffer remap

`main.cyr` remaps the framebuffer as write-combining long before `pt_init`. For a framebuffer at 1 GB or higher that reads `PDPT[n]`. After a warm restart the entry is the
last boot's, already split, so the remap wrote its entries into the last boot's page directory: one word for each 2 MB of framebuffer. Measured in QEMU on 1.59.0: the second
boot found `PDPT[2]` = 0xfffd023 and wrote 0x8000008b into physical 0xfffd000, a page that nobody had allocated yet. Nothing visible came of it, and whatever the firmware or
the bootloader had put there would have been damaged.

archaemenid's framebuffer is at about 0xd0000000, so a warm restart takes this path there too. Clearing in `pt_init` alone, the fix this issue proposed, does not reach it.
`pt_init` still has to clear as well: the early remap runs before `pmm_init`, so the page it takes for a framebuffer at 4 GB or higher is handed out again later.

## How it was tested

`warm-restart-smoke`, at `-smp 1` and `-smp 4`, under KVM and under TCG. It restarts twice. Before the second boot the harness points every entry of both pages but the first at
a page it has marked, and that page must be unchanged afterwards.

| Kernel | Result |
|---|---|
| 1.59.0 | the second boot panics |
| cleared in `pt_init` only | both restarts come up; 8 words are written into the marked page |
| 1.59.1 | passes |

## Other pages taken for zero

**None found.** By reading, at fixed addresses:

| Page | At entry |
|---|---|
| 0x3000, the page directory | `pt_init` writes all 512 entries |
| 0x8000, the start code of the other CPUs | cleared and written by `smp_build_trampoline`. It clears the first 512 bytes, which is all it uses |
| 0x6000, the test initrd (KTEST builds) | every field that is read is written first |
| 0xE00000 – 0x1000000, the kernel stacks | nothing reads a stack before writing it |
| `.bss` | gnoboot clears it |
| 0, the first page | ⚠ `apic_init` and the early framebuffer remap allocate before `pmm_init`, when the bitmap's address is still 0, so the allocator reads and sets bits at 0x80 – 0x1FF. Harmless whatever is there: `pt_init` replaces what those pages were for, and `pmm_init` starts over. Left as it is |

By measurement: a kernel changed to fill all free RAM below 512 MB (493 MB) with garbage as its first act. With 0xA5 in every byte, and with a word that reads as a present
page-table entry, it reaches the shell, restarts twice and passes `warm-restart-test`. With 0xA5, 25 sweep rows pass as well: NVMe, AHCI, virtio, HDA, VT-d, xHCI, USB storage, FAT
and exFAT, threads, `fork` and the kernel's own suite. The drivers that QEMU has no device for (r8169, the GPU) were read: they clear their pages, or write them before use.

The reading found one thing that is not about restarts, repaired in the same release:
[`2026-12-29-a-new-program-can-read-the-last-ones-stack`](2026-12-29-a-new-program-can-read-the-last-ones-stack.md).
