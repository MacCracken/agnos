# 2026-12-28 — An ELF program replaced while it loads runs as a mix of both

**Status:** ✅ **FIXED in 1.59.0** (2026-12-28). The loader finds a program's file once, holds it and reads that file to the end
(`vfs_prog_open` / `vfs_prog_read` / `vfs_prog_close`, `kernel/core/vfs.cyr`), for ELF and FAE. Measured the same way afterwards: ELF 15 launches, no mix; FAE 12
launches, none refused. `fae-smoke` scores it, and the harder case where the replaced file is freed and its blocks are taken again during the load.
**What is left:** a program written IN PLACE while it loads is still read as it changes (Linux refuses such a write, `ETXTBSY`). A FAE program's
hash refuses it. On ZFS a program replaced during its load fails to launch (−4) and never mixes; that path is not tested.
**Found on the way, and fixed with it:** the scan for a file's holders (`ext2_ino_held`) covered 16 of the 48 process slots since 1.58.0, so a file held only by
a process in slot 16 or up was freed at its last `unlink`#30 or `rename`#31. Gated by `ext2-rename-replace-smoke`'s phase H.
Was: 🔴 OPEN. Found by 1.59.0's `fae-smoke`, whose ELF half was the control for the FAE one.
**Checked against:** agnos 1.59.0 before the repair. The code was older: the loader has read this way since programs load from disk.
**Severity:** medium. It needs a program to be launched during the fraction of a second in which it is being replaced, on two or more CPUs. The
program then runs with another version's data, which can do anything, and nothing says so.

## What happens

`elf_load_from_file` looks the path up again for the head, and for every 64 KB of each segment (`vfs_read_file_at(path, …)`, `kernel/core/elf.cyr`).
Interrupts are off on its own CPU, but another CPU can rename a new file over the path in between. The rest of the load then reads the new file.

Measured on 2026-12-28 (KVM, 4 CPUs): one process launches a 3 MB program for 3.5 s while another points its name from one version to the other
every 10 ms, each time with one `rename`#31.

| Format | Ran as one version | Ran as a mix | Refused |
|---|--:|--:|--:|
| ELF | 7 | **9** | 0 |
| FAE | 0 | 0 | 37 |

FAE refuses the mix, since it matches neither head's hash. So an update cannot corrupt a FAE program, but a launch during one can fail with −8.

## Who can meet it

Anyone who updates a program while something may start it, a supervisor for example. Writing a new file and renaming it over the old one is the
careful way to do that (1.57.17 made the rename atomic), and it does not help here.

## What would fix it

Find the file once and read that file to the end: keep the inode the first lookup found, hold it for the load as an open descriptor
does (`rename` over an open file already keeps the old one readable), and read by inode. Then both formats load one version, whole, and
FAE has nothing to refuse. The FAT and ZFS paths need the same.

## How to see it

`sh scripts/smoke/fae-smoke.sh`: the four `FAEX-SWAP` lines of the `-smp 4` boot.
