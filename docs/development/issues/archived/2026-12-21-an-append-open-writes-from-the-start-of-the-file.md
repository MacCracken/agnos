# 2026-12-21 — `AO_APPEND` is accepted and ignored, so an append writes over the start of the file

**Status:** ✅ FIXED in agnos **1.58.0**, on every filesystem. ext2 and ZFS take the end of the file from the inode inside the write, under `fs_lock`,
and leave the position after the bytes (`vfs_write`, `zfs_fd_write`; the bit is in the fd entry, so a child's copy appends too). A FAT / exFAT append fd
buffers its own bytes and puts them after what the file holds when it is closed or `fsync`'d; the file and those bytes may be 4096 bytes together, and a
longer file is refused at the open. `SEEK_END` on ext2 is the inode's size. Gate: `scripts/smoke/append-smoke.sh` (`tests/append`): the table below with
two fds and with two processes, on all four, at `-smp 1` and `-smp 4`; every row failed on 1.57.20. **Now the callers can go:** cyrius `lib/io.cyr`,
sakshi `_sk_open`, agnsh `audit.cyr` and thoth `_mem_append_counted` may drop their seeks once they need 1.58.0, and kriya has to pass the bit.
*(Filed from thoth **0.56.4**. agnsh lost its audit trail to this until 1.9.14 and works around it; sakshi, cyrius and thoth do too.)*
**Checked against:** agnos **9973c772** (1.57.20), booted under QEMU + KVM, ext2. The FAT / exFAT and ZFS lines are read from the source, not run.
**Severity:** high. Data already in the file is destroyed, the write returns its full count, and nothing says so.

## What happens

The ABI declares `AO_APPEND` (`0x400`, "seek to end on each write") and says in the same row that no backend honours it. The open succeeds with the
bit set. `ext2_open` (`kernel/core/ext2.cyr:4021`) starts every fd at position 0 and keeps no open flags, and `vfs_write`'s ext2 arm
(`kernel/core/vfs.cyr:1142`) writes there.

Measured, from ring 3:

| Program | File before | On agnos | On Linux |
|---|---|---|---|
| `open("/log.txt", AO_WRONLY \| AO_APPEND)`, write `NEW\n` | `old line 1`, `old line 2` | `NEW`, `line 1`, `old line 2` | the line is added at the end |
| kriya 1.9.3's `tee -a`, run twice with `added 1` and `added 2` | `line one`, `line two`, `line three` | `added 2`, an empty line, `line two`, `line three`; exit 0 both times | all five lines |
| Two append fds, writing `a1`, `b1`, `a2`, `b2` in turn | (new) | `b1`, `b2` | `a1`, `b1`, `a2`, `b2` |
| The same, each fd seeked to the end after its open | (new) | `b1`, `b2` | `a1`, `b1`, `a2`, `b2` |

**The last row is the workaround most callers use, and it does not hold for two writers.** Each fd keeps its own position, so the second writer lands on
the first one's bytes. Only a lock held across a seek and a write is safe.

FAT and exFAT look worse: a write open is a whole-file replace at close (`kernel/core/syscall.cyr:11497`, "AO_APPEND TODO"), so an append would keep the new
bytes alone. A ZFS fd writes at its position, as ext2's does (`zfs_fd_write`).

## Who it affects

- **ark 1.5.4's transaction log** (`src/transaction.cyr:192`) opens with `O_APPEND`, locks, writes and closes, with no seek. That is the first row's
  sequence, so each transaction would write over the one before it. Read from the source, not run.
- **kriya's `tee -a`,** above. kriya drops the bit on its way down ("no agnos analogue", `src/lib/sys.cyr`), so it has to pass it once the kernel takes it.
- **sakshi's log file,** and through it every program that logs with it. It seeks once at open, so two processes sharing a log would lose lines, as in the last row.
- **agnsh, cyrius's `file_append_locked` and thoth's memory store** seek by hand, under a lock or alone in the file.
- **`>>` in a shell.** agnsh refuses it.

## The ask

**Move the position to the end of the file inside the write,** for an fd opened with `AO_APPEND`, under the `fs_lock` hold that `vfs_write`'s ext2 and
ZFS arms already take. Two things to get right:

1. **Use the inode's size, not the fd's.** The fd's cached size (payload 1) moves only with its own writes, so it is wrong as soon as another fd has written.
2. **Leave the position after the bytes written,** as `O_APPEND` does, so a `SEEK_CUR` answers the truth.

On FAT and exFAT, either load the file's content into the write-back buffer at open, or refuse the open with -1. A refusal is better than a file replaced.

## How to confirm it

The table's four rows on ext2 and ZFS, with the two writers as two processes as well as two fds of one. `SEEK_END` on the fd afterwards should equal the
file's size. Then cyrius's `lib/io.cyr`, sakshi's `_sk_open`, agnsh's `audit.cyr` and thoth's `_mem_append_counted` can drop their seeks.
