# 2026-12-10 — The boot partition is read-only, so ark cannot install a kernel

**Status:** 🟡 **OPEN** — filed from agnosticos (2026-12-10) at the operator's request. It needs a design agreed with
gnoboot first.
**Checked against:** agnos **1.57.19**, booted from the agnosticos disk image under QEMU.
**Severity:** medium. The refusal is a deliberate safety guard and is right for everything else. It blocks AGNOS installing
its own kernels.
**The other half:** gnoboot `gnoboot/docs/development/issues/2026-12-10-one-kernel-path-and-no-way-back.md`, which has the
proposed file names and boot rules.

## Why now

AGNOS is to build its own kernel, install it with `ark` and reboot into it (agnosticos `docs/development/roadmap.md`, "The
self-build loop"). The compile works: on 2026-12-10 a patched `cycc` running on agnos 1.57.19 built the whole 1.57.19
kernel in 3.9 s, byte-identical to the published `agnos-x86_64` (cyrius
`cyrius/docs/development/issues/2026-12-10-agnos-native-cycc-asks-brk-for-its-arena.md`). There is then nowhere to put it.

## What happens

gnoboot loads the kernel from `\boot\agnos` on the FAT32 boot partition (the ESP). `fat_blk_write`
(`kernel/core/fatfs.cyr`) refuses every write when the mounted FAT is the ESP, unless the kernel was built with
`FAT_ALLOW_ESP_WRITE`, which is for a smoke test.

**Measured** on the image, where the ESP is the only FAT partition and is mounted at `/mnt/fat`:

| Command | Result |
|---|---|
| `cp /bin/klug /mnt/fat/boot/agnos.new` | `input/output error`, exit 1 |
| `mv /mnt/fat/boot/agnos /mnt/fat/boot/agnos.old` | `operation not permitted`, exit 1 |
| `echo hi > /mnt/fat/boot/t.txt` | ⚠ **no error at all**. Whether the write is refused to the shell or the program, nobody is told |
| `ls /mnt/fat/boot` | `operation not permitted`, exit 1 |

**Read from the code, not measured:**

- On a disk that also has an ordinary FAT partition, that one is mounted and the ESP is not reachable at all
  (`fatfs.cyr`, "PREFER a non-ESP MSFT-Basic FAT"). The install-media layout has one (`fstest`).
- `fatfs_rename` rewrites a name in place, within one directory, 8.3 names only. That is enough for the names proposed.

## The ask

1. **A narrow way in.** Keep the guard. Allow exactly what installing a kernel needs: create or replace a candidate
   (`\boot\agnos.new`), and the renames that confirm one. Never write over the kernel that is known to boot, and never
   touch `EFI\`. Whether this is a path rule in the FAT driver or its own call is open; an ordinary program must not reach
   it by accident.
2. **The ESP is reachable on every layout**, including when another FAT partition is mounted.
3. **Confirm a good boot.** When a trial kernel has come up far enough to be trusted, rename `agnos` to `agnos.old` and
   `agnos.try` to `agnos`, flushing after each. Decide what "far enough" means: reaching `/bin/agnsh` is the natural
   first answer.
4. **Say when a write was refused.** The `echo` case above should not look like success.
5. **A smoke**, with gnoboot's half: install a good candidate, reboot, confirm; install one that cannot boot, and come
   back on the old one; cut the power between each step. Check the ESP with `fsck.fat` after each.

`ark`'s part (a kernel package whose file goes to this path) is after this. Today zugot's `base/agnos-kernel` installs to
`/boot/agnos` on the root filesystem, where gnoboot does not look.
