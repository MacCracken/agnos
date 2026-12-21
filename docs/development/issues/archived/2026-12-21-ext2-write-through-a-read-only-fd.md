# 2026-12-21 — A file's access mode is not enforced: ext2 writes through a read-only fd, ext2 and ZFS read through a write-only one

**Status:** ✅ RESOLVED in agnos **1.58.1** (2026-12-21), as the operator ruled the same day. ext2 keeps the access mode in the fd (`XF_W`, `XF_NR`), ZFS got a no-read bit (`ZK_FDNR`), and
FAT and exFAT follow the same rule in `secfile.cyr`. `append-smoke.sh` checks every mode on all four, through an inherited fd too.
⚠ **The search below missed two callers:** the boot self-test `Wstatfs` (`ext2.cyr`) wrote through an fd it had opened `AO_CREAT | AO_EXCL`, and `tests/waits`
(`stress`, `hand-w`, `hand-h`) wrote through plain read-only opens, the shape the last paragraph says the search cannot see; the full sweep found it (the
blocking-waits row). Both open with a write mode now. A later scan of every program under `tests/` and `kernel/user/` for a read-only open written in the same
function, or a write-only one read, found no other.
**Checked against:** agnos 1.58.0 and 1.57.20, on QEMU. Both behave the same, so it is not a 1.58.0 regression.
**Severity:** medium. The access mode a program asks for is ignored on ext2, so a bug or a confused program can change a file it meant only to read.
The read half is low: the program could have asked for read access.

## What happens

`write`#1 on an ext2 file never looks at how the file was opened. Measured from ring 3, writing `XYZ`:

| `open`#7 flags | `write` returned | the file afterwards |
|---|---|---|
| `AO_RDONLY` (0) on a file holding `abcdef` | 3 | `XYZdef` |
| `AO_CREAT` (0x100), new file | 3 | `XYZ` |
| `AO_CREAT \| AO_EXCL` (0x2100), new file | 3 | not read back |
| `AO_APPEND` (0x400), no write mode | 3 | `XYZ` added at the end (1.58.0) |
| `AO_WRONLY`, `AO_RDWR` | 3 | as it should be |

The other half, measured on ext2 in the same run: `read`#5 on an fd opened `AO_WRONLY` returns the data (6 bytes of 6).

The other file systems, from the code and not measured:

| | write through a read-only fd | read through a write-only fd |
|---|---|---|
| ext2 | **written** | **read** |
| ZFS | refused | **read**: `zfs_fd_read` checks no mode |
| FAT, exFAT | refused | refused |

ZFS refuses the write (`ZK_FDW`, "fd not open for writing"), and on FAT and exFAT a read fd has a tag
`vfs_write` does not write to.

## Cause

`ext2_open` (`kernel/core/ext2.cyr`) stores the position, the `AO_APPEND` bit and the inode number. The access mode is dropped, so the ext2 arm of
`vfs_write` (`kernel/core/vfs.cyr`) has nothing to check, and neither does the ext2 arm of `vfs_read`. `zfs_open` keeps a write bit (`ZK_FDW`) and an append bit (`ZK_FDAP`) but nothing that
says "not for reading".

## The ask

1. `ext2_open` keeps two bits in `payload[1]`, beside `AO_APPEND`: may write, set when `flags & 3` is not 0 (the ZFS rule), and may not read, set when it is
   `AO_WRONLY` (1).
2. The ext2 arm of `vfs_write` returns -1 without the write bit, and the ext2 arm of `vfs_read` returns -1 with the no-read bit, both before they take `fs_lock`.
3. ⚠ The write arm tests `kpayload(base, 1) == AO_APPEND`. With more bits in the word it must become a bit test, or every append silently goes back to writing at
   the position.
4. `AO_CREAT` alone still creates the file and returns an fd. That fd reads and does not write, as on Linux and on agnos's ZFS.
5. ZFS gets the same no-read bit, and `zfs_fd_read` returns -1 on it. ⚠ That word also holds the file's generation, compared to spot a reused object:
   `ZK_FDGEN` takes bits 0-60 and the two flags 61 and 62, so the new bit is 63, or the generation gets one bit less.
6. A test for each row of the tables, through an inherited fd too, with `AO_RDWR` still doing both. `append-smoke.sh` must stay green (point 3).
7. The ABI document: the `read`#5 and `write`#1 rows, and the `AO_RDONLY` and `AO_WRONLY` rows.

Prior art: Linux `vfs_write` returns `EBADF` without `FMODE_WRITE`; FreeBSD's `fget_write` does the same without `FWRITE`. The reads mirror
them: `FMODE_READ`, and `fget_read` with `FREAD`.

## Callers

A search on 2026-12-21 found **none that would break**: the own sources of the sibling repos beside this one, cyrius 6.7.24's `lib/`, and agnos's tests, smokes and boot
self-tests. It looked for a create, truncate or append flag with no write mode, by name or as a number.

- `sit` opens its store lock with `O_RDONLY | O_CREAT | O_EXCL` (`src/object_db.cyr`, copied into thoth's `src/vendor/sit-read.cyr`). It only locks that file, so it is fine.
- agora, hapi, kriya's `tee`, sit, thoth and cyrius's `file_append_locked` add `O_APPEND` to flags that already have write access.

For reads, a second search looked in the same places for a function that opens a file write-only and then reads that fd. It found none. The two hits, `tests/blk/gptwr.cyr` and
`blkwr.cyr`, use raw-disk handles (`blk_open`), which this does not touch.

What the searches cannot see: flags computed at run time, a plain read-only open that is written to later, an fd read in another function than the one that opened it, and programs outside these repos. Such a program will get
-1 from `write` or `read`; the fix is to open with the mode it needs, or `AO_RDWR`.

## Not part of this

- `AO_TRUNC` without a write mode empties the file at the open.
- On FAT and exFAT an fd opened `AO_RDWR` cannot be read, and closing it empties the file. Also 1.58.1, filed on its own: [`2026-12-21-fat-and-exfat-open-for-writing-empties-the-file`](2026-12-21-fat-and-exfat-open-for-writing-empties-the-file.md).
