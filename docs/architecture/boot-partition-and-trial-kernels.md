# The boot partition: installing a kernel that is tried once

How agnos 1.57.20 puts a new kernel where gnoboot will find it, and what keeps a bad one from leaving a machine that
cannot boot. The code is `kernel/core/esp.cyr`, the only writer the boot partition (the EFI system partition, ESP) has. The
proof is `scripts/smoke/esp-trial-smoke.sh` with `tests/bootk`.

**This is half of a contract.** The other half, and the text that decides, is gnoboot's
[`handoff-protocol.md` § 9](https://github.com/MacCracken/gnoboot/blob/main/docs/standards/handoff-protocol.md) and its ADR
0002. Change a name, a flag or the order of a step in both repositories or in neither.

⚠ **It needs gnoboot 0.10.0 or newer.** An older one never looks at `agnos.new`. `boot_info.flags` bit 5 says which kind
started this boot, and without it an install is refused (-8) and the log says to update gnoboot.

## The life of a kernel file

| `\boot\` | What it is | Who makes it |
|---|---|---|
| `agnos.tmp` | a new kernel still being written; gnoboot never looks at the name | agnos, `esp_install` |
| `agnos.new` | complete, read back and compared; nobody has started it | agnos, `esp_install` |
| `agnos.try` | the one on trial, or one whose trial failed | gnoboot, before it starts it |
| `agnos` | the default: it came up | agnos, `esp_confirm` |
| `agnos.old` | the default before it | agnos, `esp_confirm` |

A kernel that hangs, faults or loses power before it confirms has used up its one trial. The next boot is `agnos` again.
⚠ **Somebody has to reset the machine first** when it hangs or faults: the kernel's fault handlers report and halt, and no
watchdog runs.

## Invariants

1. **The state comes from `boot_info.flags`, never from the directory.** Bit 3: this kernel is on trial. Bit 4: `agnos` was
   missing or damaged and `agnos.old` is the kernel to go back to. `agnos.try` is there during a trial and after a failed
   one; a kernel that confirmed on seeing it would make the broken one the default.
2. **Nothing is written before the ESP has been proved to be the one this kernel came from.** A machine can have several.
   `esp_is_running` compares the file that should be the running kernel with the kernel's own code and constants in memory
   (the sections that are loaded and not writable). Started from a stick, agnos leaves the disk's ESP alone and the install
   answers -3. The same check makes sure that what a confirm turns into the default is the kernel that came up.
3. **Ring 3 cannot name a path on the ESP and cannot ask for the confirm.** `boot_kernel`#116 hands over an open file.
   `/mnt/fat` stays read-only when it is the ESP, and since 1.57.20 says so at `open`#7 instead of losing the data at
   `close`#6.
4. **An install clears the old candidates before it writes.** A power cut inside the firmware's own rename can leave
   `agnos.new` and `agnos.try` naming the same clusters; deleting one later could free clusters the new file has taken.
5. **Order on the medium:** clusters are marked used, then filled, then named; a file is un-named, then its clusters are
   freed. A rename is one sector. Every step of § 9 ends in a device flush. A cut can leave clusters nobody owns, which
   `fsck.fat` gives back.

⚠ Changing an order means running `ESP_CASES=cuts`. QEMU logs every write of an install and a confirm, with and without the
fallback, and after each of them (1,753) a known good kernel must start and no name may hold a broken file; then the machine
is really booted from each of the 16 states those cuts leave. Two wrong orders were tried: freeing a file's clusters before
un-naming it fails at the first write, and a confirm that ignores bit 4 leaves nothing bootable at the third.

## When a kernel has "come up"

Either of two things, both of which need a mounted root file system and a program from it running in ring 3:

- the first time a program waits for input on the console (`read`#5): the prompt is there;
- the first program ending with exit 0 (`kybernet`), for a machine whose first program never reads the console.

The emergency shell confirms nothing. The confirm is attempted once a boot.

## Its own FAT

The ESP may not be the FAT mounted at `/mnt/fat`: `fatfs_init` prefers a data partition, and `fatfs.cyr` has one set of
globals. So `esp.cyr` carries its own geometry, a one-sector window on the allocation table and one 2 MB page taken for the
length of an operation. It handles FAT16 and FAT32 with 512-byte sectors and 8.3 names, removes the long-name entries other
systems leave beside them, and refuses a file system that says it is larger than its partition.

⚠ The 32 MB ESPs the other smokes make with `mformat` are exactly that: the file system is as large as the disk image. They
boot because OVMF refuses a well-formed FAT32 of that size, which has too few clusters. Nothing can be installed on them.

## Not done

- gnoboot's trial has not run on real hardware, so neither has this. Its issue lists what iron has to show.
- `ark` does not use #116 yet. zugot's `base/agnos-kernel` still installs to `/boot/agnos` on the root file system; handing
  that file to #116 is the missing step.
- `\boot\initramfs` and `\boot\cmdline` are shared by all the kernels.
